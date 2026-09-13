import assert from 'node:assert/strict';
import {createVerify, generateKeyPairSync, randomBytes} from 'node:crypto';
import test from 'node:test';

import {encryptDeviceToken} from '../supabase/functions/notification-device/crypto.mjs';
import {createFcmSender, parseKeyring, parseServiceAccount, signAssertion} from '../workers/notifications/fcm_sender.mjs';
import {runReminderJob} from '../workers/notifications/reminder_job.mjs';

const {privateKey, publicKey} = generateKeyPairSync('rsa', {modulusLength: 2048});
const account = {
  clientEmail: 'sender@bayti-test.iam.gserviceaccount.com',
  privateKey: privateKey.export({type: 'pkcs8', format: 'pem'}),
  projectId: 'bayti-test',
};
const keyBase64 = randomBytes(32).toString('base64');
const keyring = parseKeyring('v1', keyBase64);

async function deviceRow(token, {device = 'device-1', platform = 'android', actor = 'user-1'} = {}) {
  const context = {actor, session: 'session-1', installation: 'install-1', platform};
  const {envelope} = await encryptDeviceToken(token, context, {id: 'v1', base64: keyBase64});
  return {device, ...context, envelope};
}

const jsonResponse = (status, value) => new Response(JSON.stringify(value), {status});

/** A fetch double for the OAuth and FCM endpoints. */
function fakeFetch({fcm = () => jsonResponse(200, {name: 'projects/bayti-test/messages/0:1'}),
  oauth = () => jsonResponse(200, {access_token: 'access-1', expires_in: 3600})} = {}) {
  const calls = [];
  const impl = async (url, init) => {
    calls.push({url: String(url), init});
    if (String(url) === 'https://oauth2.googleapis.com/token') return oauth(init);
    return fcm(JSON.parse(init.body).message.token, init);
  };
  return {impl, calls, fcmCalls: () => calls.filter((c) => c.url.startsWith('https://fcm.'))};
}

function sender(devices, fetch, extra = {}) {
  return createFcmSender({account, keyring, fetchImpl: fetch.impl,
    resolveDevices: async () => devices, ...extra});
}

const message = {id: 'n1', lease: 'l1', title: 'بيتي', body: 'لديك تذكير جديد. افتح التطبيق للاطلاع عليه.'};

test('the OAuth assertion is RS256, for the FCM scope, and valid for one hour', () => {
  const jwt = signAssertion(account, 1_800_000_000);
  const [header, claims, signature] = jwt.split('.');
  assert.deepEqual(JSON.parse(Buffer.from(header, 'base64url')), {alg: 'RS256', typ: 'JWT'});
  assert.deepEqual(JSON.parse(Buffer.from(claims, 'base64url')), {
    iss: account.clientEmail, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: 1_800_000_000, exp: 1_800_003_600,
  });
  assert.ok(createVerify('RSA-SHA256').update(`${header}.${claims}`).verify(publicKey, signature, 'base64url'));
});

test('an accepted send carries only the token and the generic notification', async () => {
  const fetch = fakeFetch();
  const reply = await sender([await deviceRow('fcm-token-1')], fetch)(message);

  assert.deepEqual(reply, {status: 'accepted', providerId: 'projects/bayti-test/messages/0:1'});
  const [oauth, fcm] = fetch.calls;
  assert.equal(oauth.url, 'https://oauth2.googleapis.com/token');
  const form = new URLSearchParams(oauth.init.body);
  assert.equal(form.get('grant_type'), 'urn:ietf:params:oauth:grant-type:jwt-bearer');
  assert.equal(fcm.url, 'https://fcm.googleapis.com/v1/projects/bayti-test/messages:send');
  assert.equal(fcm.init.headers.Authorization, 'Bearer access-1');
  assert.equal(fcm.init.redirect, 'error');
  assert.deepEqual(JSON.parse(fcm.init.body), {message: {token: 'fcm-token-1',
    notification: {title: message.title, body: message.body}}});
});

test('the access token is reused until a minute before it expires', async () => {
  let clock = 0;
  const fetch = fakeFetch();
  const send = sender([await deviceRow('fcm-token-1')], fetch, {now: () => clock});
  await send(message);
  clock = 58 * 60 * 1000;
  await send(message);
  assert.equal(fetch.calls.filter((c) => c.url.includes('oauth2')).length, 1);
  clock = 59 * 60 * 1000 + 1;
  await send(message);
  assert.equal(fetch.calls.filter((c) => c.url.includes('oauth2')).length, 2);
});

test('no readable Android device: nothing is sent and the attempt is a definite failure', async () => {
  const tampered = {...await deviceRow('fcm-token-1'), actor: 'user-2'};
  const ios = await deviceRow('apns-token', {platform: 'ios'});
  for (const devices of [[], [tampered], [ios]]) {
    const fetch = fakeFetch();
    assert.deepEqual(await sender(devices, fetch)(message), {status: 'failed', notAccepted: true});
    assert.equal(fetch.calls.length, 0, 'no OAuth or FCM request');
  }
});

test('an unregistered token is retired and not retried', async () => {
  const retired = [];
  const fetch = fakeFetch({fcm: () => jsonResponse(404, {error: {status: 'NOT_FOUND'}})});
  const reply = await sender([await deviceRow('dead-token', {device: 'd-dead'})], fetch,
    {retireDevice: async (id, lease, device) => retired.push([id, lease, device])})(message);
  assert.deepEqual(reply, {status: 'failed', notAccepted: true});
  assert.deepEqual(retired, [['n1', 'l1', 'd-dead']]);
});

test('one accepted device is enough; the dead one beside it is still retired', async () => {
  const retired = [];
  const fetch = fakeFetch({fcm: (token) => token === 'live'
    ? jsonResponse(200, {name: 'projects/bayti-test/messages/0:live'})
    : jsonResponse(404, {})});
  const reply = await sender([await deviceRow('dead', {device: 'd1'}), await deviceRow('live', {device: 'd2'})],
    fetch, {retireDevice: async (_, __, device) => retired.push(device)})(message);
  assert.equal(reply.status, 'accepted');
  assert.deepEqual(retired, ['d1']);
});

test('quota, overload and expired auth are retryable; the auth cache is dropped on 401', async () => {
  for (const status of [429, 503]) {
    const fetch = fakeFetch({fcm: () => jsonResponse(status, {})});
    assert.deepEqual(await sender([await deviceRow('t')], fetch)(message), {status: 'retryable', notAccepted: true});
  }
  let first = true;
  const fetch = fakeFetch({fcm: () => {
    const reply = first ? jsonResponse(401, {}) : jsonResponse(200, {name: 'projects/bayti-test/messages/0:2'});
    first = false;
    return reply;
  }});
  const send = sender([await deviceRow('t')], fetch);
  assert.equal((await send(message)).status, 'retryable');
  assert.equal((await send(message)).status, 'accepted');
  assert.equal(fetch.calls.filter((c) => c.url.includes('oauth2')).length, 2);
});

test('an internal error, a network failure or an unreadable reply is uncertain, never resent', async () => {
  const cases = [
    () => jsonResponse(500, {}),
    () => { throw new TypeError('network'); },
    () => new Response('x'.repeat(70000), {status: 200}),
    () => jsonResponse(200, {}),
  ];
  for (const fcm of cases) {
    const reply = await sender([await deviceRow('t')], fakeFetch({fcm}))(message);
    assert.deepEqual(reply, {status: 'uncertain'});
  }
});

test('when OAuth fails nothing reaches FCM, so the attempt is safely retryable', async () => {
  for (const oauth of [() => jsonResponse(400, {error: 'invalid_grant'}), () => { throw new TypeError('down'); }]) {
    const fetch = fakeFetch({oauth});
    assert.deepEqual(await sender([await deviceRow('t')], fetch)(message), {status: 'retryable', notAccepted: true});
    assert.equal(fetch.fcmCalls().length, 0);
  }
});

test('malformed configuration is refused without echoing key material', () => {
  // Not a real PEM (the repository scan rejects those); enough to pass the
  // parser's own shape check so the other fields decide the refusal.
  const secret = 'PRIVATE KEY SECRETVALUE';
  for (const text of ['not json', JSON.stringify({type: 'user', private_key: secret}),
    JSON.stringify({type: 'service_account', client_email: 'a@b', private_key: secret, project_id: 'X!'})]) {
    assert.throws(() => parseServiceAccount(text), (error) => {
      assert.equal(error.message, 'invalid_fcm_configuration');
      assert.ok(!String(error.stack).includes('SECRETVALUE'));
      return true;
    });
  }
  assert.deepEqual(parseServiceAccount(JSON.stringify({type: 'service_account',
    client_email: account.clientEmail, private_key: account.privateKey, project_id: 'bayti-test'})), account);
  assert.throws(() => parseKeyring('v1', randomBytes(16).toString('base64')));
  assert.throws(() => parseKeyring('bad id', keyBase64));
});

test('the reminder job records an FCM acceptance once, with the provider message id', async () => {
  const finished = [];
  let resolved;
  const devices = [await deviceRow('fcm-token-1')];
  const send = createFcmSender({account, keyring, fetchImpl: fakeFetch().impl,
    resolveDevices: async (id, lease) => { resolved = [id, lease]; return devices; }});
  const ports = {
    lease: async () => ({id: 'n1', lease: 'l1'}),
    begin: async () => ({recipient: 'user-1', event_key: 'k', title: 'بيتي', body: 'لديك تذكير جديد.'}),
    send,
    finish: async (...args) => { finished.push(args.slice(0, 4)); return true; },
  };
  assert.equal(await runReminderJob(ports), 'accepted');
  assert.deepEqual(resolved, ['n1', 'l1']);
  assert.deepEqual(finished, [['n1', 'l1', 'accepted', 'projects/bayti-test/messages/0:1']]);
});
