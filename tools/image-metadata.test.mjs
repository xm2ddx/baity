import test from 'node:test';
import assert from 'node:assert/strict';
import {digest} from '../supabase/functions/documents-gateway/handler.mjs';
import {runDocumentJob} from '../workers/media/document_job.mjs';
import {
  ImageStructureError,
  detectDocumentType,
  findSensitiveImageMetadata,
  withImageMetadataCheck,
} from '../workers/media/image_metadata.mjs';

const ascii = text => [...text].map(character => character.charCodeAt(0));
const segment = (marker, payload) =>
  [0xff, marker, (payload.length + 2) >> 8, (payload.length + 2) & 0xff, ...payload];
const chunk = (type, data) => [
  (data.length >>> 24) & 0xff, (data.length >>> 16) & 0xff, (data.length >>> 8) & 0xff, data.length & 0xff,
  ...ascii(type), ...data, 0, 0, 0, 0,
];

// Same shapes as the app's fixtures (apps/mobile/test/support/document_picker_fake.dart).
const jfif = segment(0xe0, [...ascii('JFIF'), 0, 1, 2, 0, 0, 1, 0, 1, 0, 0]);
const scan = [...segment(0xdb, [0, 1, 2]), ...segment(0xda, [1, 2]), 0x11, 0x22, 0xff, 0x00, 0x33, 0xff, 0xd9];
const jpeg = (...extra) => Uint8Array.from([0xff, 0xd8, ...jfif, ...extra.flat(), ...scan]);
const exifGps = segment(0xe1, [...ascii('Exif'), 0, 0, ...ascii('GPSLatitude=24.7136')]);
const xmp = segment(0xe1, [...ascii('http://ns.adobe.com/xap/1.0/'), 0, ...ascii('<x:xmpmeta/>')]);
const comment = segment(0xfe, ascii('secret comment'));
const png = (...chunks) => Uint8Array.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
  ...chunk('IHDR', new Array(13).fill(1)), ...chunks.flat(), ...chunk('IDAT', [7, 8, 9]), ...chunk('IEND', []),
]);
const pdf = Uint8Array.from(ascii('%PDF-1.7\n1 0 obj\n<<>>\nendobj\n%%EOF'));

test('the type is read from the bytes', () => {
  assert.equal(detectDocumentType(jpeg()), 'image/jpeg');
  assert.equal(detectDocumentType(png()), 'image/png');
  assert.equal(detectDocumentType(pdf), 'application/pdf');
  assert.equal(detectDocumentType(Uint8Array.from(ascii('<html>'))), null);
});

test('location, XMP and comments in a JPEG are found', () => {
  assert.deepEqual(findSensitiveImageMetadata(jpeg(exifGps)), ['jpeg:exif']);
  assert.deepEqual(findSensitiveImageMetadata(jpeg(xmp, comment)), ['jpeg:comment', 'jpeg:xmp']);
  assert.deepEqual(findSensitiveImageMetadata(jpeg(segment(0xed, ascii('Photoshop 3.0')))), ['jpeg:iptc']);
});

test('text and EXIF chunks in a PNG are found', () => {
  const author = chunk('tEXt', [...ascii('Author'), 0, ...ascii('Owner Name')]);
  assert.deepEqual(findSensitiveImageMetadata(png(author, chunk('eXIf', ascii('GPS')))), ['png:eXIf', 'png:tEXt']);
});

test('an image the app already cleared, and a PDF, carry no findings', () => {
  assert.deepEqual(findSensitiveImageMetadata(jpeg()), [], 'JFIF, tables and scan data are not metadata');
  assert.deepEqual(findSensitiveImageMetadata(png()), []);
  assert.deepEqual(findSensitiveImageMetadata(pdf), []);
});

test('an image that cannot be walked is not declared free of metadata', () => {
  assert.throws(() => findSensitiveImageMetadata(Uint8Array.from([0xff, 0xd8, 0xff, 0xe1, 0x7f, 0xff, 1, 2])), ImageStructureError);
  const full = png();
  assert.throws(() => findSensitiveImageMetadata(full.subarray(0, full.length - 12)), ImageStructureError, 'no IEND');
});

async function job(bytes) {
  return {job: 'job-1', lease: 'lease-1', key: 'object-1', bytes: bytes.byteLength, sha256: await digest(bytes)};
}

function worker(bytes, scanner) {
  const completed = [];
  const scanned = [];
  const ports = {
    lease: () => job(bytes),
    read: async () => new Blob([bytes]).stream(),
    verify: withImageMetadataCheck(async (input, signal) => {
      scanned.push(input.byteLength);
      return scanner(input, signal);
    }),
    completeScan: async (_job, report) => { completed.push(report); },
  };
  return {ports, completed, scanned};
}

const cleanScanner = async () => ({
  verdict: 'clean', decoded: true, malware: 'clean', activeContent: false,
  definitionsAgeHours: 1, mime: 'image/jpeg', pages: 1,
});

test('a photo that still carries its location is rejected, not retried forever', async () => {
  const {ports, completed, scanned} = worker(jpeg(exifGps), cleanScanner);
  assert.equal(await runDocumentJob(ports, 'scan_document'), 'rejected');
  assert.equal(completed[0].verdict, 'rejected');
  assert.equal(completed[0].reason, 'sensitive_metadata');
  assert.deepEqual(completed[0].findings, ['jpeg:exif']);
  assert.deepEqual(scanned, [], 'a certain rejection does not need the scanner');
});

test('an image that cannot be walked is rejected with its reason', async () => {
  const broken = Uint8Array.from([0xff, 0xd8, 0xff, 0xe1, 0x7f, 0xff, 1, 2]);
  const {ports, completed} = worker(broken, cleanScanner);
  assert.equal(await runDocumentJob(ports, 'scan_document'), 'rejected');
  assert.equal(completed[0].reason, 'image_structure');
});

test('a cleared photo still goes through the scanner and becomes ready', async () => {
  const {ports, completed, scanned} = worker(jpeg(), cleanScanner);
  assert.equal(await runDocumentJob(ports, 'scan_document'), 'ready');
  assert.equal(scanned.length, 1);
  assert.equal(completed[0].sensitiveMetadata, false);
  assert.equal(completed[0].verdict, 'clean');
});

test('a scanner outage on a cleared photo is still an outage, never clean', async () => {
  const {ports, completed} = worker(jpeg(), async () => ({...(await cleanScanner()), malware: 'unavailable'}));
  await assert.rejects(runDocumentJob(ports, 'scan_document'), /verification_unavailable/);
  assert.deepEqual(completed, []);

  const silent = worker(jpeg(), async () => null);
  await assert.rejects(runDocumentJob(silent.ports, 'scan_document'), /verification_unavailable/);
});

test('a scanner that itself reports retained metadata keeps its answer', async () => {
  const {ports, completed} = worker(png(), async () => ({...(await cleanScanner()), sensitiveMetadata: true}));
  await assert.rejects(runDocumentJob(ports, 'scan_document'), /verification_unavailable/);
  assert.deepEqual(completed, []);
});
