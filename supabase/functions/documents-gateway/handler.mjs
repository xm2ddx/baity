// Runtime-neutral HTTP boundary: tested with Node's Request/Response and hosted
// by Deno. Authentication and storage are injected; no caller-chosen bucket/key.
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MAX_BYTES = 20 * 1024 * 1024;
const safeHeaders = {
  'Cache-Control': 'no-store, private',
  'Pragma': 'no-cache',
  'X-Content-Type-Options': 'nosniff',
  'Content-Security-Policy': "default-src 'none'; sandbox",
};

export class GatewayError extends Error {
  constructor(status = 503, code = 'unavailable') { super(code); this.status = status; this.code = code; }
}

export async function readBounded(stream, maximum, signal) {
  if (!stream || !Number.isSafeInteger(maximum) || maximum < 1 || maximum > MAX_BYTES) {
    throw new GatewayError(400, 'invalid_body');
  }
  const reader = stream.getReader();
  let onAbort;
  const aborted = new Promise((_, reject) => {
    onAbort = () => reject(new GatewayError(408, 'request_timeout'));
    signal.addEventListener('abort', onAbort, {once: true});
    if (signal.aborted) onAbort();
  });
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const {value, done} = await Promise.race([reader.read(), aborted]);
      if (done) break;
      size += value.byteLength;
      if (size > maximum) throw new GatewayError(413, 'too_large');
      chunks.push(value);
    }
    const bytes = new Uint8Array(size);
    let offset = 0;
    for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
    return bytes;
  } catch (error) {
    // A hostile stalled source must not delay the error response via cancel().
    void reader.cancel().catch(() => {});
    throw error;
  } finally {
    signal.removeEventListener('abort', onAbort);
    reader.releaseLock();
  }
}

export async function digest(bytes) {
  const hash = await crypto.subtle.digest('SHA-256', bytes);
  return [...new Uint8Array(hash)].map(n => n.toString(16).padStart(2, '0')).join('');
}

export function createDocumentHandler(ports, {timeoutMs = 20000} = {}) {
  return async request => {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), timeoutMs);
    const onAbort = () => abort.abort();
    request.signal.addEventListener('abort', onAbort, {once: true});
    if (request.signal.aborted) abort.abort();
    try {
      if (!['GET', 'PUT'].includes(request.method)) throw new GatewayError(405, 'method_not_allowed');
      const token = request.headers.get('Authorization');
      if (!token?.startsWith('Bearer ') || token.length > 12000) throw new GatewayError(401, 'unauthenticated');
      const identity = await ports.authenticate(token, abort.signal);
      if (!identity || !UUID.test(identity.actor) || !UUID.test(identity.session)) throw new GatewayError(401, 'unauthenticated');
      const url = new URL(request.url);
      if (request.headers.has('Range')) throw new GatewayError(416, 'range_not_supported');
      if (request.method === 'PUT') {
        const intent = url.searchParams.get('intent');
        if (!intent || !UUID.test(intent) || [...url.searchParams.keys()].some(k => k !== 'intent')) {
          throw new GatewayError(400, 'invalid_request');
        }
        const context = await ports.begin(identity, intent, abort.signal);
        const declared = request.headers.get('Content-Length');
        if (declared !== null && (!/^\d+$/.test(declared) || Number(declared) !== context.bytes)) {
          throw new GatewayError(400, 'size_mismatch');
        }
        const bytes = await readBounded(request.body, context.bytes, abort.signal);
        if (bytes.byteLength !== context.bytes) throw new GatewayError(400, 'size_mismatch');
        const hash = await digest(bytes); // never accept a client hash as evidence
        // Recheck the bound session just before Storage; finish also rechecks the
        // DB state. A race leaves a tracked object for purge, never ready data.
        await ports.authenticate(token, abort.signal);
        await ports.put(context, bytes, abort.signal);
        await ports.finish(identity, intent, bytes.byteLength, hash, abort.signal);
        return Response.json({document: context.document, state: 'quarantined'}, {status: 202, headers: safeHeaders});
      }
      const document = url.searchParams.get('document');
      if (!document || !UUID.test(document) || [...url.searchParams.keys()].some(k => k !== 'document')) {
        throw new GatewayError(400, 'invalid_request');
      }
      const context = await ports.resolve(identity, document, abort.signal);
      const source = await ports.get(context, abort.signal);
      const bytes = await readBounded(source, context.bytes, abort.signal);
      if (bytes.byteLength !== context.bytes || await digest(bytes) !== context.sha256) {
        throw new GatewayError(503, 'content_unavailable');
      }
      // Revocation while downloading must prevent delivery, not merely the next
      // request. Every request re-resolves scope; no capability URL is returned.
      const current = await ports.resolve(identity, document, abort.signal);
      if (current.key !== context.key || current.sha256 !== context.sha256) throw new GatewayError(404, 'not_found');
      const extension = {'application/pdf': 'pdf', 'image/png': 'png', 'image/jpeg': 'jpg'}[context.mime];
      if (!extension) throw new GatewayError(503, 'content_unavailable');
      return new Response(bytes, {headers: {
        ...safeHeaders, 'Content-Type': context.mime,
        'Content-Length': String(bytes.byteLength),
        'Content-Disposition': `attachment; filename="document.${extension}"`,
      }});
    } catch (error) {
      const safe = error instanceof GatewayError ? error : new GatewayError();
      return Response.json({error: safe.code}, {status: safe.status, headers: safeHeaders});
    } finally {
      clearTimeout(timer);
      request.signal.removeEventListener('abort', onAbort);
    }
  };
}
