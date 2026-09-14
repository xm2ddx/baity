import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import net from 'node:net';
import test from 'node:test';

import {createClamdScanner} from '../workers/media/clamd.mjs';
import {inspectDocument, UndecodableDocument} from '../workers/media/document_inspect.mjs';
import {runDocumentJob} from '../workers/media/document_job.mjs';
import {createScanPorts, createVerifier} from '../workers/media/scan_worker.mjs';

const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

function png(width, height) {
  const bytes = new Uint8Array(8 + 25 + 12);
  bytes.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const view = new DataView(bytes.buffer);
  view.setUint32(8, 13);
  bytes.set([...'IHDR'].map((c) => c.charCodeAt(0)), 12);
  view.setUint32(16, width);
  view.setUint32(20, height);
  bytes.set([8, 2, 0, 0, 0], 24);
  view.setUint32(33, 0);
  bytes.set([...'IEND'].map((c) => c.charCodeAt(0)), 37);
  return bytes;
}

function jpeg(width, height, {withFrame = true} = {}) {
  const frame = withFrame
    ? [0xff, 0xc0, 0x00, 0x11, 0x08, height >> 8, height & 0xff, width >> 8, width & 0xff, 0x03,
      0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01]
    : [];
  return new Uint8Array([0xff, 0xd8, ...frame, 0xff, 0xda, 0x00, 0x02, 0x00, 0xff, 0xd9]);
}

const pdf = (body) => new TextEncoder().encode(
  `%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R 4 0 R]/Count 2>>endobj\n` +
  `3 0 obj<</Type/Page>>endobj\n4 0 obj<</Type/Page>>endobj\n${body}\n%%EOF\n`);

test('inspection reads dimensions and pages from the bytes', () => {
  assert.deepEqual(
    [inspectDocument(png(640, 480)).width, inspectDocument(png(640, 480)).height],
    [640, 480],
  );
  const photo = inspectDocument(jpeg(1024, 768));
  assert.equal(photo.mime, 'image/jpeg');
  assert.deepEqual([photo.width, photo.height, photo.pages], [1024, 768, 1]);
  const document = inspectDocument(pdf(''));
  assert.deepEqual([document.mime, document.pages, document.activeContent, document.encrypted],
    ['application/pdf', 2, false, false]);
});

test('active PDFs, encrypted PDFs and unwalkable images are flagged', () => {
  assert.equal(inspectDocument(pdf('5 0 obj<</S/JavaScript/JS(app.alert(1))>>endobj')).activeContent, true);
  assert.equal(inspectDocument(pdf('trailer<</OpenAction 6 0 R>>')).activeContent, true);
  assert.equal(inspectDocument(pdf('trailer<</Encrypt 7 0 R>>')).encrypted, true);
  assert.throws(() => inspectDocument(jpeg(10, 10, {withFrame: false})), UndecodableDocument);
  assert.throws(() => inspectDocument(png(20000, 10)), UndecodableDocument);
  assert.throws(() => inspectDocument(new TextEncoder().encode('%PDF-1.4 no end')), UndecodableDocument);
  assert.throws(() => inspectDocument(new TextEncoder().encode('GIF89a')), UndecodableDocument);
});

async function fakeClamd({signatureDate = new Date(Date.now() - 2 * 3600000)} = {}) {
  const server = net.createServer((socket) => {
    let buffer = Buffer.alloc(0);
    socket.on('data', (chunk) => {
      buffer = Buffer.concat([buffer, chunk]);
      if (buffer.toString('latin1').startsWith('zVERSION\0')) {
        socket.end(`ClamAV 1.5.3/27800/${signatureDate.toUTCString()}\0`);
        return;
      }
      if (!buffer.toString('latin1').startsWith('zINSTREAM\0')) return;
      let offset = 10;
      const payload = [];
      while (offset + 4 <= buffer.length) {
        const length = buffer.readUInt32BE(offset);
        if (length === 0) {
          const text = Buffer.concat(payload).toString('latin1');
          socket.end(text.includes('EICAR') ? 'stream: Eicar-Signature FOUND\0' : 'stream: OK\0');
          return;
        }
        if (offset + 4 + length > buffer.length) return;
        payload.push(buffer.subarray(offset + 4, offset + 4 + length));
        offset += 4 + length;
      }
    });
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  return {port: server.address().port, close: () => new Promise((resolve) => server.close(resolve))};
}

test('clamd: clean, infected, signature age, and an outage is an error', async (t) => {
  const clamd = await fakeClamd();
  t.after(clamd.close);
  const scan = createClamdScanner({port: clamd.port, chunkSize: 7, timeoutMs: 2000});

  const clean = await scan(new TextEncoder().encode('an ordinary invoice'));
  assert.equal(clean.malware, 'clean');
  assert.ok(clean.definitionsAgeHours > 1.9 && clean.definitionsAgeHours < 2.1);
  assert.equal((await scan(new TextEncoder().encode('xx EICAR xx'))).malware, 'infected');

  const closed = createClamdScanner({port: 1, timeoutMs: 500});
  await assert.rejects(closed(new Uint8Array([1])), /clamd_unavailable/);
});

function scanServer(bytes, {job = {}} = {}) {
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  const leased = {
    job: uid(1), lease: uid(2), kind: 'scan_document', document: uid(3),
    bucket: 'bayti-private', key: uid(4), bytes: bytes.byteLength, sha256, ...job,
  };
  const calls = [];
  const fetchImpl = async (url, init) => {
    const u = new URL(url);
    calls.push({path: u.pathname, body: init.body ? JSON.parse(init.body) : null});
    if (u.pathname.endsWith('/lease_document_job')) return new Response(JSON.stringify(leased));
    if (u.pathname.startsWith('/storage/v1/object/')) return new Response(bytes);
    if (u.pathname.endsWith('/complete_document_scan')) return new Response(null, {status: 204});
    return new Response('nope', {status: 404});
  };
  return {calls, fetchImpl, completed: () => calls.find((c) => c.path.endsWith('/complete_document_scan'))?.body};
}

const scanPorts = (server, scanner) => createScanPorts({
  url: 'https://project.supabase.co', secretKey: 'sb_secret_test', fetchImpl: server.fetchImpl,
  verify: createVerifier({scanner}),
});

test('a clean image becomes ready with its real dimensions', async () => {
  const bytes = png(800, 600);
  const server = scanServer(bytes);
  const outcome = await runDocumentJob(scanPorts(server, async () => ({malware: 'clean', definitionsAgeHours: 1})), 'scan_document');
  assert.equal(outcome, 'ready');
  const sent = server.completed();
  assert.deepEqual(
    [sent.p_verdict, sent.p_mime, sent.p_width, sent.p_height, sent.p_pages, sent.p_bytes],
    ['clean', 'image/png', 800, 600, 1, bytes.byteLength],
  );
});

test('an active PDF is rejected without asking the antivirus', async () => {
  let asked = false;
  const server = scanServer(pdf('5 0 obj<</S/JavaScript/JS(x)>>endobj'));
  const outcome = await runDocumentJob(scanPorts(server, async () => { asked = true; return {malware: 'clean', definitionsAgeHours: 1}; }), 'scan_document');
  assert.equal(outcome, 'rejected');
  assert.equal(asked, false);
  assert.deepEqual([server.completed().p_verdict, server.completed().p_mime], ['rejected', null]);
});

test('stale signatures or a scanner outage never complete the job', async () => {
  const stale = scanServer(png(10, 10));
  await assert.rejects(
    runDocumentJob(scanPorts(stale, async () => ({malware: 'clean', definitionsAgeHours: 30})), 'scan_document'),
    /verification_unavailable/,
  );
  assert.equal(stale.completed(), undefined);

  const down = scanServer(png(10, 10));
  await assert.rejects(runDocumentJob(scanPorts(down, async () => { throw new Error('clamd_unavailable'); }), 'scan_document'));
  assert.equal(down.completed(), undefined);
});

test('bytes that do not match the recorded hash are never scanned', async () => {
  const server = scanServer(png(10, 10), {job: {sha256: 'b'.repeat(64)}});
  await assert.rejects(
    runDocumentJob(scanPorts(server, async () => ({malware: 'clean', definitionsAgeHours: 1})), 'scan_document'),
    /content_mismatch/,
  );
  assert.equal(server.completed(), undefined);
});
