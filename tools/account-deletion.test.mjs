import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('account deletion: code, blockers, grace period, cancel and purge', async (t) => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  const call = async (user, fn, args = [], role = 'authenticated') =>
    (await as(user, `select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(',')}) v`, args, role))[0].v;
  const svc = (fn, args = []) => call(1, fn, args, 'service_role');
  const rejects = (promise, code = '42501') => assert.rejects(promise, (e) => e.code === code);
  const verifiedChallenge = async () => {
    const id = await call(1, 'begin_account_reauth');
    await svc('attest_home_reauth', [uid(1), uid(101), id]);
    return id;
  };
  const profile = async (user) =>
    (await db.query('select * from public.profiles where id=$1', [uid(user)])).rows[0];

  const sole = await call(1, 'create_home', ['منزلي وحدي', 'owner', uid(7001)]);
  const shared = await call(1, 'create_home', ['منزل مشترك', 'owner', uid(7002)]);
  const friend = await call(2, 'create_home', ['منزل صديق', 'owner', uid(7003)]);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'MEMBER'),($3,$4,'MEMBER')",
    [shared, uid(3), friend, uid(1)],
  );

  await t.test('the plan names homes that block and homes that go with the account', async () => {
    const plan = await call(1, 'account_deletion_plan');
    assert.deepEqual(plan.blocked_homes.map((h) => h.name), ['منزل مشترك']);
    assert.deepEqual(plan.deleted_homes.map((h) => h.name), ['منزلي وحدي']);
  });

  await t.test('deletion needs a verified account code, and a shared home blocks it', async () => {
    const unverified = await call(1, 'begin_account_reauth');
    await rejects(call(1, 'request_account_deletion', [unverified]));

    const homeChallenge = await call(1, 'begin_home_reauth', [sole, 'delete_home']);
    await svc('attest_home_reauth', [uid(1), uid(101), homeChallenge]);
    await rejects(call(1, 'request_account_deletion', [homeChallenge]), '42501');

    const accountChallenge = await verifiedChallenge();
    await rejects(call(1, 'delete_home', [sole, accountChallenge, 1]), '42501');
    await rejects(call(1, 'request_account_deletion', [accountChallenge]), '22023');
    assert.equal((await profile(1)).status, 'active');
  });

  await t.test('scheduling locks the account for 30 days and can be cancelled', async () => {
    await db.query('delete from public.home_members where home_id=$1', [shared]);
    const challenge = await verifiedChallenge();
    const {deletion_due_at: due} = await call(1, 'request_account_deletion', [challenge]);
    const days = (new Date(due) - Date.now()) / 86400000;
    assert.ok(days > 29.99 && days <= 30, `due in ${days} days`);

    // Locked like A08: reads come back empty and commands are refused.
    assert.equal((await as(1, 'select * from public.list_my_homes()')).length, 0);
    await rejects(call(1, 'create_home', ['bad', 'owner', uid(7009)]));
    await rejects(call(1, 'begin_account_reauth'));
    assert.equal((await call(1, 'my_account')).status, 'deleting');
    await rejects(call(2, 'cancel_account_deletion'), '22023');

    // The app signs out right after scheduling; a second session of the same
    // account can end itself, and is then shut out.
    await db.query('insert into auth.sessions(id,user_id) values($1,$2)', [uid(7101), uid(1)]);
    const asSecondSession = (sql) => db.transaction(async (tx) => {
      await tx.exec('set local role authenticated');
      await tx.query("select set_config('request.jwt.claims',$1,true)", [
        JSON.stringify({sub: uid(1), session_id: uid(7101), role: 'authenticated'}),
      ]);
      return (await tx.query(sql)).rows;
    });
    await asSecondSession('select public.revoke_current_session()');
    await rejects(asSecondSession('select public.my_account()'));

    await call(1, 'cancel_account_deletion');
    assert.equal((await call(1, 'my_account')).status, 'active');
    assert.equal((await profile(1)).deletion_due_at, null);
    assert.ok((await as(1, 'select * from public.list_my_homes()')).length >= 2);
  });

  await t.test('clients cannot list or purge accounts, and anonymous callers read nothing', async () => {
    await rejects(call(1, 'due_account_deletions', [10]));
    await rejects(call(1, 'prepare_account_purge', [uid(1)]));
    await rejects(call(1, 'my_account', [], 'anon'));
    await rejects(call(1, 'account_deletion_plan', [], 'anon'));
  });

  await t.test('at the due date owned homes go, then the Auth user deletes cleanly', async () => {
    await call(1, 'request_account_deletion', [await verifiedChallenge()]);
    assert.equal(await svc('prepare_account_purge', [uid(1)]), 'not_due');

    await db.query(
      "update public.profiles set deletion_requested_at=now()-interval '31 days', deletion_due_at=now()-interval '1 minute' where id=$1",
      [uid(1)],
    );
    await rejects(call(1, 'cancel_account_deletion'), '22023');
    assert.deepEqual(await svc('due_account_deletions', [10]), [uid(1)]);

    await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'VIEWER')", [shared, uid(4)]);
    assert.equal(await svc('prepare_account_purge', [uid(1)]), 'blocked');
    assert.equal((await db.query('select lifecycle from public.homes where id=$1', [sole])).rows[0].lifecycle, 'active');
    await db.query('delete from public.home_members where home_id=$1', [shared]);

    // Rows elsewhere that point at the user must not stop the Auth deletion.
    await db.query(
      "insert into private.home_invitations(home_id,invited_email,token_digest,role,invited_by) values($1,'friend@example.test',decode('0102','hex'),'MEMBER',$2)",
      [friend, uid(1)],
    );
    const transfer = await call(2, 'begin_home_reauth', [friend, 'transfer_home', uid(1)]);
    assert.ok(transfer);

    assert.equal(await svc('prepare_account_purge', [uid(1)]), 'waiting_for_homes');
    assert.equal((await db.query('select * from public.home_members where user_id=$1', [uid(1)])).rows.length, 0);
    const lifecycles = (await db.query('select lifecycle from public.homes where id = any($1)', [[sole, shared]])).rows;
    assert.deepEqual(lifecycles.map((r) => r.lifecycle), ['deleting', 'deleting']);

    for (const {id} of (await db.query('select id from private.deletion_jobs where home_id = any($1)', [[sole, shared]])).rows) {
      await svc('finish_empty_home_deletion', [id]);
    }
    assert.equal(await svc('prepare_account_purge', [uid(1)]), 'ready');

    await db.query('delete from auth.users where id=$1', [uid(1)]);
    assert.equal(await profile(1), undefined);
    assert.equal((await db.query('select * from private.home_invitations where invited_by=$1', [uid(1)])).rows.length, 0);
    assert.equal((await db.query('select * from private.reauth_challenges where target_user_id=$1', [uid(1)])).rows.length, 0);
    assert.equal((await db.query('select * from public.homes where id=$1', [friend])).rows.length, 1);
    assert.equal(await svc('prepare_account_purge', [uid(1)]), 'gone');
  });
});
