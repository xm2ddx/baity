import assert from 'node:assert/strict';
import test from 'node:test';

import {createStoragePurgePorts, runStoragePurge} from '../workers/storage/storage_purge.mjs';

const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const job = (n, over = {}) => ({
  job: uid(n), lease: uid(n + 100), kind: 'purge_document', document: uid(n + 200),
  bucket: 'bayti-private', key: uid(n + 300), bytes: 10, sha256: 'a'.repeat(64), ...over,
});

function fakeServer({jobs = [], due = [], keepAfterDelete = false, headStatus = null, deleteStatus = 200} = {}) {
  const calls = [];
  const queue = [...jobs];
  const objects = new Set(jobs.map((j) => j.key));
  const json = (value) => new Response(JSON.stringify(value));
  const fetchImpl = async (url, init) => {
    const u = new URL(url);
    calls.push({path: u.pathname, method: init.method, headers: init.headers, body: init.body, redirect: init.redirect});
    if (u.pathname.startsWith('/rest/v1/rpc/')) {
      switch (u.pathname.slice('/rest/v1/rpc/'.length)) {
        case 'sweep_document_jobs': return json(3);
        case 'lease_document_job': return json(queue.shift() ?? null);
        case 'complete_document_purge': return new Response(null, {status: 204});
        case 'due_home_deletions': return json(due);
        case 'finish_empty_home_deletion': return new Response(null, {status: 204});
        case 'purge_expired_exports': return json(2);
        case 'purge_client_error_reports': return json(4);
      }
    }
    if (u.pathname.startsWith('/storage/v1/object/bayti-private/')) {
      const key = u.pathname.split('/').pop();
      if (init.method === 'DELETE') {
        if (!keepAfterDelete) objects.delete(key);
        return new Response('{}', {status: deleteStatus});
      }
      if (headStatus) return new Response('down', {status: headStatus});
      return objects.has(key)
        ? new Response('x', {status: 206})
        : new Response('{"statusCode":"404","error":"not_found","message":"Object not found"}', {status: 400});
    }
    return new Response('nope', {status: 404});
  };
  return {calls, fetchImpl};
}

const ports = (server, key = 'sb_secret_test') =>
  createStoragePurgePorts({url: 'https://project.supabase.co', secretKey: key, fetchImpl: server.fetchImpl});

test('purges files, proves they are gone, then finishes homes and exports', async () => {
  const server = fakeServer({jobs: [job(1), job(2)], due: [{job: uid(900), home: uid(901)}]});
  const counts = await runStoragePurge(ports(server));

  assert.deepEqual(counts, {swept: 3, purged: 2, homes_finished: 1, exports_purged: 2, error_reports_purged: 4, failed: 0});
  const order = server.calls.map((c) => `${c.method} ${c.path.replace(/\/[0-9a-f-]{36}$/, '/:id')}`);
  const firstDelete = order.indexOf('DELETE /storage/v1/object/bayti-private/:id');
  const firstComplete = order.indexOf('POST /rest/v1/rpc/complete_document_purge');
  assert.ok(firstDelete >= 0 && firstDelete < firstComplete, 'delete happens before completion');
  assert.ok(order.includes('POST /rest/v1/rpc/finish_empty_home_deletion'));
  for (const call of server.calls) {
    assert.equal(call.redirect, 'error');
    assert.equal(call.headers.apikey, 'sb_secret_test');
    assert.equal(call.headers.Authorization, undefined);
  }
});

test('an object that survives deletion is never reported purged', async () => {
  const server = fakeServer({jobs: [job(1)], keepAfterDelete: true});
  const counts = await runStoragePurge(ports(server), {purgeLimit: 1});
  assert.equal(counts.purged, 0);
  assert.equal(counts.failed, 1);
  assert.ok(!server.calls.some((c) => c.path.endsWith('complete_document_purge')));
});

test('a storage outage on the absence check is not absence', async () => {
  const server = fakeServer({jobs: [job(1)], headStatus: 503});
  const counts = await runStoragePurge(ports(server), {purgeLimit: 1});
  assert.equal(counts.failed, 1);
  assert.ok(!server.calls.some((c) => c.path.endsWith('complete_document_purge')));
});

test('a job naming another bucket or a non-uuid key touches no storage', async () => {
  const server = fakeServer({jobs: [job(1, {bucket: 'public'}), job(2, {key: '../../etc'})]});
  const counts = await runStoragePurge(ports(server), {purgeLimit: 2});
  assert.equal(counts.failed, 2);
  assert.ok(!server.calls.some((c) => c.path.startsWith('/storage/')));
});

test('a legacy service_role key also travels as Bearer; bad configuration is refused', async () => {
  const server = fakeServer();
  await runStoragePurge(ports(server, 'eyJlegacy.jwt.value'));
  assert.equal(server.calls[0].headers.Authorization, 'Bearer eyJlegacy.jwt.value');
  assert.throws(() => createStoragePurgePorts({url: 'http://project.supabase.co', secretKey: 'sb_secret_x'}));
  assert.throws(() => createStoragePurgePorts({url: 'https://project.supabase.co', secretKey: 'sb_publishable_x'}));
});
