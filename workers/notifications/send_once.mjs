import {readFileSync} from 'node:fs';
import {createFcmSender, parseKeyring, parseServiceAccount} from './fcm_sender.mjs';
import {runReminderJob} from './reminder_job.mjs';
import {createReminderPorts} from './rpc_ports.mjs';

// Explicit bounded send run: at most REMINDER_SEND_LIMIT jobs (default 20), then
// exit. No timers or daemon. Secrets come from the host environment only:
//   SUPABASE_URL, SUPABASE_SECRET_KEY, DEVICE_TOKEN_KEY_ID,
//   DEVICE_TOKEN_ENCRYPTION_KEY, FCM_SERVICE_ACCOUNT_FILE (path to the JSON key).
try {
  const limit = Number(process.env.REMINDER_SEND_LIMIT ?? 20);
  if (!Number.isInteger(limit) || limit < 1 || limit > 200) throw new Error('invalid_limit');
  const account = parseServiceAccount(readFileSync(process.env.FCM_SERVICE_ACCOUNT_FILE ?? '', 'utf8'));
  const keyring = parseKeyring(process.env.DEVICE_TOKEN_KEY_ID, process.env.DEVICE_TOKEN_ENCRYPTION_KEY);
  let ports;
  const send = createFcmSender({
    account, keyring,
    resolveDevices: (id, lease, signal) => ports.resolveDevices(id, lease, signal),
    retireDevice: (id, lease, device, signal) => ports.retireDevice(id, lease, device, signal),
  });
  ports = createReminderPorts({url: process.env.SUPABASE_URL,
    secretKey: process.env.SUPABASE_SECRET_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY, send});
  const results = {};
  for (let i = 0; i < limit; i++) {
    const result = await runReminderJob(ports);
    results[result] = (results[result] ?? 0) + 1;
    if (result === 'idle' || result === 'unavailable') break;
  }
  // Counts only: no recipients, tokens, message ids or provider responses.
  process.stdout.write(`${JSON.stringify(results)}\n`);
  if (results.unavailable) process.exitCode = 1;
} catch (_) {
  process.stderr.write('Reminder sending could not start. Check server configuration.\n');
  process.exitCode = 1;
}
