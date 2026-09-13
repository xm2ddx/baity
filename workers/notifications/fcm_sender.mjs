/** Server-only Firebase Cloud Messaging (HTTP v1) sender for reminder jobs.
 * Only node:crypto and fetch: the service account key never leaves this
 * process and is never logged. Sends the generic title and body only — no data
 * payload, home, item or device details.
 *
 * Reply contract (reminder_job.mjs): `accepted` needs a provider message id;
 * `retryable`/`failed` carry notAccepted:true only when FCM definitively did
 * not accept, or nothing was sent. Anything ambiguous is `uncertain`.
 */
import {createSign} from 'node:crypto';
import {decryptDeviceToken} from '../../supabase/functions/notification-device/crypto.mjs';

const TOKEN_URL = 'https://oauth2.googleapis.com/token';
const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const PROJECT_ID = /^[a-z][a-z0-9-]{4,29}$/;
const KEY_ID = /^[A-Za-z0-9_-]{1,32}$/;
const MAX_RESPONSE_BYTES = 65536;

const invalid = () => new Error('invalid_fcm_configuration');

export function parseServiceAccount(text) {
  let json;
  try {
    json = JSON.parse(text);
  } catch (_) {
    throw invalid();
  }
  if (json?.type !== 'service_account' || typeof json.client_email !== 'string'
    || !json.client_email.includes('@') || typeof json.private_key !== 'string'
    || !json.private_key.includes('PRIVATE KEY') || typeof json.project_id !== 'string'
    || !PROJECT_ID.test(json.project_id)) throw invalid();
  return {clientEmail: json.client_email, privateKey: json.private_key, projectId: json.project_id};
}

/** The keyring the notification-device gateway encrypts with: one key id and a
 * base64 32-byte AES key (DEVICE_TOKEN_KEY_ID / DEVICE_TOKEN_ENCRYPTION_KEY). */
export function parseKeyring(id, base64) {
  if (typeof id !== 'string' || !KEY_ID.test(id) || typeof base64 !== 'string'
    || Buffer.from(base64, 'base64').length !== 32) throw invalid();
  return {[id]: base64};
}

/** OAuth 2.0 service-account assertion (RS256), valid for the maximum hour. */
export function signAssertion(account, nowSeconds) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const input = `${encode({alg: 'RS256', typ: 'JWT'})}.${encode({
    iss: account.clientEmail, scope: SCOPE, aud: TOKEN_URL, iat: nowSeconds, exp: nowSeconds + 3600,
  })}`;
  const signature = createSign('RSA-SHA256').update(input).sign(account.privateKey, 'base64url');
  return `${input}.${signature}`;
}

class Unreadable extends Error {}

async function readBounded(response) {
  const reader = response.body?.getReader();
  if (!reader) return '';
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const {done, value} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > MAX_RESPONSE_BYTES) {
        await reader.cancel();
        throw new Unreadable();
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  return Buffer.concat(chunks).toString('utf8');
}

export function createFcmSender({account, keyring, resolveDevices, retireDevice,
  fetchImpl = fetch, now = () => Date.now(), timeoutMs = 10000}) {
  if (!account?.projectId || !keyring || Object.keys(keyring).length === 0
    || typeof resolveDevices !== 'function' || !Number.isInteger(timeoutMs)
    || timeoutMs < 1 || timeoutMs > 30000) throw invalid();
  let cached = null;

  async function post(url, init, signal) {
    const abort = new AbortController();
    const cancel = () => abort.abort();
    signal?.addEventListener('abort', cancel, {once: true});
    if (signal?.aborted) abort.abort();
    const timer = setTimeout(cancel, timeoutMs);
    try {
      const response = await fetchImpl(url, {...init, signal: abort.signal, redirect: 'error'});
      const text = await readBounded(response);
      let json = null;
      try {
        json = JSON.parse(text);
      } catch (_) {}
      return {status: response.status, json};
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener('abort', cancel);
    }
  }

  async function accessToken(signal) {
    if (cached && cached.expiresAt > now() + 60000) return cached.token;
    const assertion = signAssertion(account, Math.floor(now() / 1000));
    const {status, json} = await post(TOKEN_URL, {
      method: 'POST',
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: new URLSearchParams({grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion}).toString(),
    }, signal);
    if (status !== 200 || typeof json?.access_token !== 'string' || !json.access_token
      || !Number.isFinite(json.expires_in) || json.expires_in <= 0) throw new Error('fcm_auth_unavailable');
    cached = {token: json.access_token, expiresAt: now() + Math.min(json.expires_in, 3600) * 1000};
    return cached.token;
  }

  async function retire(id, lease, device, signal) {
    if (typeof retireDevice !== 'function') return;
    try {
      await retireDevice(id, lease, device, signal);
    } catch (_) {
      // Best effort: the next resolve still returns it, and FCM refuses it again.
    }
  }

  return async function send({id, lease, title, body, signal}) {
    const devices = await resolveDevices(id, lease, signal);
    if (!Array.isArray(devices)) throw new Error('fcm_unavailable');
    const targets = [];
    for (const device of devices) {
      // Android only: no APNs credentials or iOS adapter exist yet.
      if (device?.platform !== 'android') continue;
      try {
        targets.push({device: device.device, token: await decryptDeviceToken(device.envelope, {
          actor: device.actor, session: device.session,
          installation: device.installation, platform: device.platform,
        }, keyring)});
      } catch (_) {
        // Unreadable or bound to another context: never sent.
      }
    }
    if (targets.length === 0) return {status: 'failed', notAccepted: true};

    let authorization;
    try {
      authorization = `Bearer ${await accessToken(signal)}`;
    } catch (_) {
      // Nothing reached FCM, so a later attempt cannot duplicate a message.
      return {status: 'retryable', notAccepted: true};
    }

    let accepted = null;
    let retry = false;
    let unknown = false;
    for (const {device, token} of targets) {
      let reply;
      try {
        reply = await post(`https://fcm.googleapis.com/v1/projects/${account.projectId}/messages:send`, {
          method: 'POST',
          headers: {Authorization: authorization, 'Content-Type': 'application/json'},
          body: JSON.stringify({message: {token, notification: {title, body}}}),
        }, signal);
      } catch (_) {
        unknown = true; // timeout or network: FCM may have accepted it
        continue;
      }
      if (reply.status === 200) {
        if (typeof reply.json?.name === 'string' && reply.json.name.trim()) accepted ??= reply.json.name;
        else unknown = true;
      } else if (reply.status === 404) {
        await retire(id, lease, device, signal); // UNREGISTERED: the token is dead
      } else if (reply.status === 400 || reply.status === 403) {
        // INVALID_ARGUMENT / SENDER_ID_MISMATCH: refused for this token
      } else if (reply.status === 401 || reply.status === 429 || reply.status === 503) {
        if (reply.status === 401) cached = null;
        retry = true; // explicitly not processed
      } else {
        unknown = true; // INTERNAL (500) or anything undocumented
      }
    }
    if (accepted) return {status: 'accepted', providerId: accepted.slice(-200)};
    if (unknown) return {status: 'uncertain'};
    if (retry) return {status: 'retryable', notAccepted: true};
    return {status: 'failed', notAccepted: true};
  };
}
