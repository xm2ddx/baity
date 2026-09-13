import {createAccountPurgePorts, runAccountPurge} from './account_purge.mjs';

// Explicit bounded purge run: up to ACCOUNT_PURGE_LIMIT due accounts (default
// 20), then exit. No timers or daemon. Needs SUPABASE_URL and
// SUPABASE_SECRET_KEY from the host environment; prints counts only.
try {
  const limit = Number(process.env.ACCOUNT_PURGE_LIMIT ?? 20);
  if (!Number.isInteger(limit) || limit < 1 || limit > 200) throw new Error('invalid_limit');
  const ports = createAccountPurgePorts({
    url: process.env.SUPABASE_URL,
    secretKey: process.env.SUPABASE_SECRET_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY,
  });
  const counts = await runAccountPurge(ports, {limit});
  process.stdout.write(`${JSON.stringify(counts)}\n`);
  if (counts.failed > 0) process.exitCode = 1;
} catch (_) {
  process.stderr.write('Account purge could not start. Check server configuration.\n');
  process.exitCode = 1;
}
