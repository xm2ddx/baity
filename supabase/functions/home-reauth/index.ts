// Re-authentication verifier for sensitive home operations (§26).
//
// The database refuses `delete_home` and `transfer_home` unless a challenge row
// carries a server attestation, and only this function may attest. The client can
// therefore never self-certify a fresh identity proof.
//
// Flow: `request` mails a fresh code to the address on the caller's own account
// (never an address from the request body); `verify` proves possession of that
// inbox right now and then attests the challenge that the caller's own session
// opened. A verified code is consumed once, by one challenge, for one session.
//
// Why an email code and not the provider's native reauthenticate(): that nonce is
// only consumable by a password update, and this product has no password. See
// ADR-0005.
// This Edge entrypoint deploys independently; keep its exact dependency explicit.
// deno-lint-ignore no-import-prefix
import { createClient } from 'npm:@supabase/supabase-js@2.116.0';

type Action = 'request' | 'verify';

interface RequestBody {
  action?: unknown;
  challenge?: unknown;
  code?: unknown;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const CODE = /^\d{6,8}$/;

const url = Deno.env.get('SUPABASE_URL') ?? '';
// The deploy guide sets SUPABASE_SECRET_KEY; the legacy injected names stay as fallbacks.
const publishableKey = Deno.env.get('SB_PUBLISHABLE_KEY') ??
  Deno.env.get('SUPABASE_PUBLISHABLE_KEY') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? '';
const secretKey = Deno.env.get('SUPABASE_SECRET_KEY') ?? Deno.env.get('SB_SECRET_KEY') ??
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';

/** Structured, redacted logging: no code, no address, no token, ever. */
function log(event: string, fields: Record<string, string | number> = {}): void {
  const rendered = Object.entries(fields)
    .map(([key, value]) => `${key}=${value}`)
    .join(' ');
  console.log(rendered ? `${event} ${rendered}` : event);
}

function fail(status: number, code: string, correlationId: string): Response {
  log('reauth_rejected', { status, code, correlation_id: correlationId });
  return Response.json({ error: code }, { status });
}

/**
 * Reads `session_id` out of an access token that the Auth server has already
 * confirmed is authentic. Parsing without verifying would be unsafe on its own,
 * so this is only called after getUser() succeeds.
 */
function sessionIdFrom(accessToken: string): string | null {
  const payload = accessToken.split('.')[1];
  if (!payload) return null;
  try {
    const normalized = payload.replace(/-/g, '+').replace(/_/g, '/');
    const padded = normalized.padEnd(normalized.length + ((4 - (normalized.length % 4)) % 4), '=');
    const claims = JSON.parse(atob(padded)) as { session_id?: unknown };
    return typeof claims.session_id === 'string' && UUID.test(claims.session_id)
      ? claims.session_id
      : null;
  } catch {
    return null;
  }
}

async function handle(request: Request): Promise<Response> {
  const correlationId = crypto.randomUUID();
  if (request.method !== 'POST') return fail(405, 'method_not_allowed', correlationId);
  if (!url || !publishableKey || !secretKey) {
    return fail(503, 'unavailable', correlationId);
  }

  const authorization = request.headers.get('Authorization') ?? '';
  const accessToken = authorization.toLowerCase().startsWith('bearer ')
    ? authorization.slice(7).trim()
    : '';
  if (!accessToken) return fail(401, 'unauthenticated', correlationId);

  let body: RequestBody;
  try {
    body = (await request.json()) as RequestBody;
  } catch {
    return fail(400, 'invalid_request', correlationId);
  }

  const action = body.action as Action;
  const challenge = body.challenge;
  if ((action !== 'request' && action !== 'verify') || typeof challenge !== 'string' ||
      !UUID.test(challenge)) {
    return fail(400, 'invalid_request', correlationId);
  }

  // The caller's identity comes from the Auth server, not from the request body.
  const caller = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${accessToken}` } },
  });
  const { data: userData, error: userError } = await caller.auth.getUser();
  const user = userData?.user;
  if (userError || !user?.email || !user.email_confirmed_at) {
    return fail(401, 'unauthenticated', correlationId);
  }
  const sessionId = sessionIdFrom(accessToken);
  if (!sessionId) return fail(401, 'unauthenticated', correlationId);

  // A client that keeps nothing: it must not adopt or replace the caller's session.
  const verifier = createClient(url, publishableKey, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  const service = createClient(url, secretKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Every send and guess is counted on the challenge before it reaches Auth: the
  // provider's own limits see only this function's address, not the user.
  const noteStep = async (step: Action): Promise<Response | null> => {
    const { data, error } = await service.rpc('note_reauth_step', {
      p_actor: user.id,
      p_session: sessionId,
      p_challenge: challenge,
      p_step: step,
    });
    if (error) return fail(503, 'unavailable', correlationId);
    return data === true ? null : fail(429, 'rate_limited', correlationId);
  };

  if (action === 'request') {
    const refused = await noteStep('request');
    if (refused) return refused;
    const { error } = await verifier.auth.signInWithOtp({
      email: user.email,
      options: { shouldCreateUser: false },
    });
    if (error) {
      const status = error.status === 429 ? 429 : 503;
      return fail(status, status === 429 ? 'rate_limited' : 'unavailable', correlationId);
    }
    log('reauth_code_sent', { correlation_id: correlationId });
    return Response.json({ ok: true }, { status: 200 });
  }

  const code = body.code;
  if (typeof code !== 'string' || !CODE.test(code)) {
    return fail(400, 'invalid_request', correlationId);
  }
  const refused = await noteStep('verify');
  if (refused) return refused;

  const { data: verified, error: verifyError } = await verifier.auth.verifyOtp({
    email: user.email,
    token: code,
    type: 'email',
  });
  if (verifyError || verified?.user?.id !== user.id) {
    const status = verifyError?.status === 429 ? 429 : 403;
    return fail(status, status === 429 ? 'rate_limited' : 'denied', correlationId);
  }

  // Verification mints a session we never wanted. Drop it immediately, and only
  // this one: a global sign-out would evict the user from their other devices.
  try {
    await verifier.auth.signOut({ scope: 'local' });
  } catch {
    log('reauth_throwaway_signout_failed', { correlation_id: correlationId });
  }

  const { error: attestError } = await service.rpc('attest_home_reauth', {
    p_actor: user.id,
    p_session: sessionId,
    p_challenge: challenge,
  });
  if (attestError) return fail(403, 'denied', correlationId);

  log('reauth_attested', { correlation_id: correlationId });
  return Response.json({ ok: true }, { status: 200 });
}

Deno.serve(async (request: Request) => {
  try {
    return await handle(request);
  } catch (error) {
    // Never echo a provider payload: it can carry an address or a token.
    log('reauth_unhandled', { type: error instanceof Error ? error.name : 'unknown' });
    return Response.json({ error: 'unavailable' }, { status: 503 });
  }
});
