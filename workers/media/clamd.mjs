// ClamAV daemon client over TCP (docs.clamav.net/manual/Usage/ClamdProtocol.html):
// `zVERSION\0` for the signature database date, `zINSTREAM\0` with
// <4-byte big-endian length><data> chunks ended by a zero-length chunk.
// Any reply other than "stream: OK" or "stream: <name> FOUND" is an outage,
// never a verdict, so a broken scanner cannot mark a file clean.
import net from 'node:net';

export function createClamdScanner({
  host = '127.0.0.1',
  port = 3310,
  timeoutMs = 20000,
  chunkSize = 64 * 1024,
  now = () => Date.now(),
} = {}) {
  function exchange(write, signal) {
    return new Promise((resolve, reject) => {
      const socket = net.createConnection({host, port});
      const chunks = [];
      let settled = false;
      const finish = (error, value) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        signal?.removeEventListener('abort', onAbort);
        socket.destroy();
        if (error) reject(error);
        else resolve(value);
      };
      const timer = setTimeout(() => finish(new Error('clamd_unavailable')), timeoutMs);
      const onAbort = () => finish(new Error('clamd_unavailable'));
      signal?.addEventListener('abort', onAbort, {once: true});
      socket.on('error', () => finish(new Error('clamd_unavailable')));
      socket.on('data', (chunk) => {
        chunks.push(chunk);
        const all = Buffer.concat(chunks);
        if (all.length > 4096) return finish(new Error('clamd_unavailable'));
        const end = all.indexOf(0);
        if (end >= 0) finish(null, all.subarray(0, end).toString('utf8').trim());
      });
      socket.on('end', () => finish(null, Buffer.concat(chunks).toString('utf8').replace(/\0/g, '').trim()));
      socket.on('connect', () => write(socket));
    });
  }

  async function definitionsAgeHours(signal) {
    const reply = await exchange((socket) => socket.end('zVERSION\0'), signal);
    const match = reply.match(/^ClamAV [^/]+\/\d+\/(.+)$/);
    const at = match ? Date.parse(match[1]) : NaN;
    if (!Number.isFinite(at)) throw new Error('clamd_unavailable');
    return Math.max(0, (now() - at) / 3600000);
  }

  async function scan(bytes, signal) {
    const reply = await exchange((socket) => {
      socket.write('zINSTREAM\0');
      for (let offset = 0; offset < bytes.length; offset += chunkSize) {
        const part = bytes.subarray(offset, Math.min(offset + chunkSize, bytes.length));
        const length = Buffer.alloc(4);
        length.writeUInt32BE(part.length);
        socket.write(length);
        socket.write(part);
      }
      socket.write(Buffer.alloc(4));
    }, signal);
    if (reply === 'stream: OK') return {malware: 'clean'};
    const found = reply.match(/^stream: (.+) FOUND$/);
    if (found) return {malware: 'infected', signature: found[1]};
    throw new Error('clamd_unavailable');
  }

  return async (bytes, signal) => {
    const age = await definitionsAgeHours(signal);
    const result = await scan(bytes, signal);
    return {...result, definitionsAgeHours: age};
  };
}
