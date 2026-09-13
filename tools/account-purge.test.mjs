import assert from 'node:assert/strict';
import test from 'node:test';

import {createAccountPurgePorts, runAccountPurge} from '../workers/accounts/account_purge.mjs';

const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

function fakeServer({due = [], steps = {}, deleteStatus = 200} = {}) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    const u = new URL(url);
    calls.push({path: u.pathname, method: init.method, headers: init.headers, body: init.body, redirect: init.redirect});
    if (u.pathname === '/rest/v1/rpc/due_account_deletions') return new Response(JSON.stringify(due));
    if (u.pathname === '/rest/v1/rpc/prepare_account_purge') {
      const {p_user: id} = JSON.parse(init.body);
      const step = steps[id];
      return step instanceof Error ? new Response('down', {status: 503}) : new Response(JSON.stringify(step));
    }
    if (u.pathname.startsWith('/auth/v1/admin/users/')) return new Response('{}', {status: deleteStatus});
    return new Response('not found', {status: 404});
  };
  return {calls, fetchImpl};
}

const ports = (server, key = 'sb_secret_test') =>
  createAccountPurgePorts({url: 'https://project.supabase.co', secretKey: key, fetchImpl: server.fetchImpl});

test('a ready account is deleted through the Auth admin API; other steps are only counted', async () => {
  const server = fakeServer({
    due: [uid(1), uid(2), uid(3), uid(4)],
    steps: {[uid(1)]: 'ready', [uid(2)]: 'waiting_for_homes', [uid(3)]: 'blocked', [uid(4)]: 'gone'},
  });
  const counts = await runAccountPurge(ports(server), {limit: 5});

  assert.deepEqual(counts, {deleted: 1, waiting_for_homes: 1, blocked: 1, not_due: 0, gone: 1, failed: 0});
  const deletes = server.calls.filter((c) => c.method === 'DELETE');
  assert.deepEqual(deletes.map((c) => c.path), [`/auth/v1/admin/users/${uid(1)}`]);
  assert.equal(JSON.parse(server.calls[0].body).p_limit, 5);
  for (const call of server.calls) assert.equal(call.redirect, 'error');
});

test('secret keys go on the apikey header only; a legacy service_role key also as Bearer', async () => {
  const modern = fakeServer({due: [uid(1)], steps: {[uid(1)]: 'ready'}});
  await runAccountPurge(ports(modern));
  for (const call of modern.calls) {
    assert.equal(call.headers.apikey, 'sb_secret_test');
    assert.equal(call.headers.Authorization, undefined);
  }
  const legacy = fakeServer({due: [uid(1)], steps: {[uid(1)]: 'ready'}});
  await runAccountPurge(ports(legacy, 'eyJlegacy.jwt.value'));
  for (const call of legacy.calls) assert.equal(call.headers.Authorization, 'Bearer eyJlegacy.jwt.value');
});

test('an already deleted Auth user counts as deleted; a server error counts as failed', async () => {
  const gone = fakeServer({due: [uid(1)], steps: {[uid(1)]: 'ready'}, deleteStatus: 404});
  assert.equal((await runAccountPurge(ports(gone))).deleted, 1);

  const broken = fakeServer({due: [uid(1), uid(2)], steps: {[uid(1)]: 'ready', [uid(2)]: new Error()}, deleteStatus: 500});
  assert.deepEqual(await runAccountPurge(ports(broken)), {
    deleted: 0, waiting_for_homes: 0, blocked: 0, not_due: 0, gone: 0, failed: 2,
  });
});

test('malformed ids or unknown steps never reach the Auth API', async () => {
  const server = fakeServer({due: ['not-a-uuid', uid(1)], steps: {[uid(1)]: 'something_else'}});
  const counts = await runAccountPurge(ports(server));
  assert.equal(counts.failed, 2);
  assert.equal(server.calls.filter((c) => c.method === 'DELETE').length, 0);
});

test('unsafe configuration is refused before any request', () => {
  for (const config of [
    {url: 'http://project.supabase.co', secretKey: 'sb_secret_x'},
    {url: 'https://project.supabase.co/path', secretKey: 'sb_secret_x'},
    {url: 'https://project.supabase.co', secretKey: 'sb_publishable_x'},
    {url: 'https://project.supabase.co', secretKey: ''},
  ]) {
    assert.throws(() => createAccountPurgePorts({...config, fetchImpl: async () => { throw new Error('called'); }}));
  }
});
