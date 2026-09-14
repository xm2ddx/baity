import {createStoragePurgePorts, runStoragePurge} from './storage_purge.mjs';

// Explicit bounded run: up to STORAGE_PURGE_LIMIT purge jobs (default 50) and
// STORAGE_HOME_LIMIT home deletions (default 20), then exit. Needs SUPABASE_URL
// and SUPABASE_SECRET_KEY from the host environment; prints counts only.
try {
  const purgeLimit = Number(process.env.STORAGE_PURGE_LIMIT ?? 50);
  const homeLimit = Number(process.env.STORAGE_HOME_LIMIT ?? 20);
  for (const limit of [purgeLimit, homeLimit]) {
    if (!Number.isInteger(limit) || limit < 1 || limit > 200) throw new Error('invalid_limit');
  }
  const ports = createStoragePurgePorts({
    url: process.env.SUPABASE_URL,
    secretKey: process.env.SUPABASE_SECRET_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY,
  });
  const counts = await runStoragePurge(ports, {purgeLimit, homeLimit});
  process.stdout.write(`${JSON.stringify(counts)}\n`);
  if (counts.failed > 0) process.exitCode = 1;
} catch (_) {
  process.stderr.write('Storage purge could not start. Check server configuration.\n');
  process.exitCode = 1;
}
