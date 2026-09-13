import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startDatabase, uid } from './db-harness.mjs';

test('phase 2 migrations and authorization in PostgreSQL', async (t) => {
  const { db, as, close } = await startDatabase({ log: true });
  t.after(close);
  const denies = async (user, sql, args = [], code = '42501') => {
    await assert.rejects(as(user, sql, args), (e) => e.code === code);
  };
  const create = async (user, key, name = 'منزلي') => (await as(user, 'select public.create_home($1,$2,$3) as id', [name, 'owner', uid(key)]))[0].id;
  const h1 = await create(1, 201);
  const h2 = await create(2, 202);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')", [h1, uid(3), uid(4), uid(5)]);

  await t.test('A01 owner positive and A02 cross-home read isolation', async () => {
    assert.equal((await as(1, 'select id from public.homes'))[0].id, h1);
    assert.equal((await as(2, 'select id from public.homes'))[0].id, h2);
    assert.equal((await as(1, 'select * from public.homes where id=$1', [h2])).length, 0);
    await denies(1, 'select public.rename_home($1,$2,1)', [h2, 'bad']);
  });
  await t.test('no anonymous reads or command execution', async () => {
    await assert.rejects(as(1, 'select * from public.homes', [], 'anon'), (e) => e.code === '42501');
    await assert.rejects(as(1, 'select public.create_home($1,$2,$3)', ['bad', 'owner', uid(500)], 'anon'), (e) => e.code === '42501');
  });
  await t.test('all client direct writes and role escalation denied', async () => {
    await denies(1, 'delete from public.homes where id=$1', [h1]);
    await denies(1, 'update public.homes set owner_id=$1 where id=$2', [uid(2), h1]);
    await denies(4, "update public.home_members set role='ADMIN' where user_id=$1", [uid(4)]);
    await denies(4, 'select public.invite_home_member($1,$2,$3)', [h1, 'user6@example.test', 'ADMIN']);
    await denies(3, 'select public.invite_home_member($1,$2,$3)', [h1, 'user6@example.test', 'MEMBER']);
  });
  await t.test('A03 viewer sees only projection; cannot mutate', async () => {
    assert.equal((await as(5, 'select * from public.homes')).length, 0);
    const rows = await as(5, 'select * from public.list_my_homes()');
    assert.equal(rows[0].id, h1); assert.equal(rows[0].tenure, null);
    assert.ok(!Object.hasOwn(rows[0], 'owner_id'));
    await denies(5, 'select public.rename_home($1,$2,1)', [h1, 'bad']);
  });
  await t.test('household directory scopes names and never exposes invitation tokens', async () => {
    const roles = async (user) => (await as(user, 'select * from public.list_home_members($1)', [h1])).map((r) => r.role);
    assert.deepEqual(await roles(1), ['OWNER', 'ADMIN', 'MEMBER', 'VIEWER']);
    assert.deepEqual(await roles(3), ['OWNER', 'ADMIN', 'MEMBER', 'VIEWER']);
    assert.deepEqual(await roles(4), ['MEMBER']);
    assert.deepEqual(await roles(5), ['VIEWER']);
    // A non-member gets an empty set instead of an error, so existence never leaks.
    assert.deepEqual(await roles(2), []);
    const invite = (await as(1, 'select public.invite_home_member($1,$2,$3) as value', [h1, 'directory@example.test', 'VIEWER']))[0].value;
    const pending = await as(1, 'select * from public.list_home_invitations($1)', [h1]);
    assert.equal(pending.length, 1);
    assert.equal(pending[0].state, 'pending');
    assert.ok(!Object.keys(pending[0]).some((key) => /token|digest/.test(key)));
    assert.deepEqual(await as(3, 'select * from public.list_home_invitations($1)', [h1]), []);
    assert.deepEqual(await as(5, 'select * from public.list_home_invitations($1)', [h1]), []);
    await as(1, 'select public.revoke_home_invitation($1,$2)', [h1, invite.invitation_id]);
    assert.equal((await as(1, 'select * from public.list_home_invitations($1)', [h1]))[0].state, 'revoked');
  });
  await t.test('admin rename and stale revision conflict', async () => {
    assert.equal((await as(3, 'select public.rename_home($1,$2,1) as rev', [h1, 'فيلا الرياض']))[0].rev, 2);
    await denies(1, 'select public.rename_home($1,$2,1)', [h1, 'old'], '40001');
  });
  await t.test('idempotency: same key same home; changed payload rejected', async () => {
    assert.equal(await create(1, 201), h1);
    await denies(1, 'select public.create_home($1,$2,$3)', ['different', 'owner', uid(201)], '22023');
  });
  await t.test('validation and quota fail without partial writes', async () => {
    await denies(1, 'select public.create_home($1,$2,$3)', ['', 'owner', uid(299)], '23514');
    assert.equal((await as(1, 'select id from public.homes')).length, 1);
  });
  await t.test('invitations are recipient-bound, single-use and revocable', async () => {
    const invite = (await as(1, 'select public.invite_home_member($1,$2,$3) as value', [h1, 'user6@example.test', 'MEMBER']))[0].value;
    await denies(2, 'select public.accept_home_invitation($1)', [invite.token]);
    assert.equal((await as(6, 'select public.accept_home_invitation($1) as id', [invite.token]))[0].id, h1);
    await denies(6, 'select public.accept_home_invitation($1)', [invite.token]);
    const other = (await as(1, 'select public.invite_home_member($1,$2,$3) as value', [h1, 'user7@example.test', 'VIEWER']))[0].value;
    await as(1, 'select public.revoke_home_invitation($1,$2)', [h1, other.invitation_id]);
    await denies(7, 'select public.accept_home_invitation($1)', [other.token]);
  });
  await t.test('A05 revoked member loses access using existing JWT claims', async () => {
    await as(1, 'select public.revoke_home_member($1,$2)', [h1, uid(6)]);
    assert.equal((await as(6, 'select * from public.list_my_homes()')).length, 0);
  });
  await t.test('A08 deleting account and removed session cannot access', async () => {
    // A scheduled deletion always carries its dates (profiles_deletion_schedule, 0030).
    await db.query("update public.profiles set status='deleting',deletion_requested_at=now(),deletion_due_at=now()+interval '30 days' where id=$1", [uid(4)]);
    assert.equal((await as(4, 'select * from public.homes')).length, 0);
    await denies(4, 'select public.create_home($1,$2,$3)', ['bad', 'owner', uid(304)]);
    await db.query('delete from auth.sessions where user_id=$1', [uid(7)]);
    await denies(7, 'select public.create_home($1,$2,$3)', ['bad', 'owner', uid(307)]);
  });
  await t.test('private tables and reauth attestation are server-only', async () => {
    await denies(1, 'select * from private.audit_events');
    await denies(1, 'select public.attest_home_reauth($1,$2,$3)', [uid(1), uid(101), uid(999)]);
  });
  await t.test('A12 delete requires bound verified receipt, then generation-fenced purge', async () => {
    const challenge = (await as(2, 'select public.begin_home_reauth($1,$2) as id', [h2, 'delete_home']))[0].id;
    await denies(2, 'select public.delete_home($1,$2,1)', [h2, challenge]);
    await as(2, 'select public.attest_home_reauth($1,$2,$3)', [uid(2), uid(102), challenge], 'service_role');
    await denies(1, 'select public.delete_home($1,$2,2)', [h1, challenge]);
    const job = (await as(2, 'select public.delete_home($1,$2,1) as id', [h2, challenge]))[0].id;
    assert.equal((await as(2, 'select * from public.list_my_homes()')).length, 0);
    await denies(2, 'select public.delete_home($1,$2,1)', [h2, challenge]);
    await as(2, 'select public.finish_empty_home_deletion($1)', [job], 'service_role');
    await as(2, 'select public.finish_empty_home_deletion($1)', [job], 'service_role');
    assert.equal((await db.query('select * from public.homes where id=$1', [h2])).rows.length, 0);
    await denies(2, 'select public.create_home($1,$2,$3)', ['منزلي', 'owner', uid(202)]);
  });
  await t.test('ownership transfer requires recipient acceptance and removes previous owner access', async () => {
    const challenge = (await as(1, 'select public.begin_home_reauth($1,$2,$3) as id', [h1, 'transfer_home', uid(3)]))[0].id;
    await as(1, 'select public.attest_home_reauth($1,$2,$3)', [uid(1), uid(101), challenge], 'service_role');
    await denies(1, 'select public.transfer_home($1,$2,$3,2)', [h1, uid(3), challenge]);
    await as(3, 'select public.accept_ownership($1,2)', [h1]);
    await as(1, 'select public.transfer_home($1,$2,$3,2)', [h1, uid(3), challenge]);
    assert.equal((await as(1, 'select * from public.list_my_homes()')).length, 0);
    assert.equal((await as(3, 'select * from public.list_my_homes()'))[0].role, 'OWNER');
  });
  await t.test('A16 app session revocation denies still-valid JWT', async () => {
    await as(3, 'select public.revoke_current_session()');
    assert.equal((await as(3, 'select * from public.list_my_homes()')).length, 0);
    await denies(3, 'select public.create_home($1,$2,$3)', ['bad', 'owner', uid(999)]);
  });
  await t.test('all application tables have RLS and server-owned audit is immutable to clients', async () => {
    const rows = (await db.query("select relname from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','private') and c.relkind='r' and not c.relrowsecurity")).rows;
    assert.deepEqual(rows, []);
    assert.ok((await db.query('select count(*)::int as n from private.audit_events')).rows[0].n > 0);
  });
});
