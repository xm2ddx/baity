import {createReminderPorts} from './rpc_ports.mjs';
import {runReminderSweep} from './scheduler.mjs';

// Explicit one-shot synchronization. No timers, daemon, provider or send loop.
try {
  const ports=createReminderPorts({url:process.env.SUPABASE_URL,
    secretKey:process.env.SUPABASE_SECRET_KEY??process.env.SUPABASE_SERVICE_ROLE_KEY});
  const result=await runReminderSweep(ports,{after:process.env.REMINDER_AFTER||null});
  // Cursor is an internal home UUID, not a credential. Persist it in the host's
  // job state on partial/failure; reset to null only after a completed sweep.
  process.stdout.write(`${JSON.stringify(result)}\n`);
  if(result.status==='failed') process.exitCode=1;
} catch(_) {
  process.stderr.write('Reminder synchronization could not start. Check server configuration.\n');
  process.exitCode=1;
}
