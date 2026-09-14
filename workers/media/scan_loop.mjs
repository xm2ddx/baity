import {createClamdScanner} from './clamd.mjs';
import {createScanPorts, createVerifier, runScanBatch} from './scan_worker.mjs';

// Long-running scanner for the container (Dockerfile next to this file): one
// bounded batch every SCAN_INTERVAL_SECONDS (default 30). SCAN_ONCE=1 runs a
// single batch and exits. Needs SUPABASE_URL, SUPABASE_SECRET_KEY, and a clamd
// at CLAMD_HOST:CLAMD_PORT. Prints counts only.
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

try {
  const interval = Number(process.env.SCAN_INTERVAL_SECONDS ?? 30);
  const limit = Number(process.env.SCAN_LIMIT ?? 20);
  const port = Number(process.env.CLAMD_PORT ?? 3310);
  if (!Number.isInteger(interval) || interval < 5 || interval > 3600
    || !Number.isInteger(limit) || limit < 1 || limit > 200
    || !Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('invalid_configuration');
  }
  const ports = createScanPorts({
    url: process.env.SUPABASE_URL,
    secretKey: process.env.SUPABASE_SECRET_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY,
    verify: createVerifier({
      scanner: createClamdScanner({host: process.env.CLAMD_HOST ?? '127.0.0.1', port}),
    }),
  });
  let stopping = false;
  for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => { stopping = true; });
  do {
    const counts = await runScanBatch(ports, {limit});
    process.stdout.write(`${JSON.stringify(counts)}\n`);
    if (process.env.SCAN_ONCE === '1' || process.argv.includes('--once')) {
      if (counts.failed > 0) process.exitCode = 1;
      break;
    }
    await sleep(interval * 1000);
  } while (!stopping);
} catch (_) {
  process.stderr.write('Document scanner could not start. Check server configuration.\n');
  process.exitCode = 1;
}
