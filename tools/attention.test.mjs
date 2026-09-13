import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('attention feed uses live scoped sources and the home calendar', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 19000;
  const key = () => uid(sequence++);
  const value = async (user, name, args) => (await as(user,
    `select public.${name}(${args.map((_, i) => `$${i+1}`).join(',')}) value`, args))[0].value;
  const home = await value(1, 'create_home', ['تنبيهات', 'owner', key()]);
  const other = await value(2, 'create_home', ['آخر', 'owner', key()]);
  const asset = await value(1, 'create_asset', [home, null, 'tv', 'تلفاز', key()]);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'MEMBER'),($1,$3,'VIEWER'),($1,$4,'ADMIN')",
    [home, uid(3), uid(4), uid(5)]);
  const feed = (user=1, target=home, role='authenticated') => as(user,
    `select * from jsonb_to_recordset(public.list_home_attention($1)) as r(source_kind text,source_id uuid,
      asset_id uuid,asset_name text,title text,due_on date,days_remaining integer,priority text)`, [target], role);

  await t.test('empty is not a synthetic all-clear alert', async () => {
    assert.deepEqual(await feed(), []);
  });
  await t.test('day boundaries and source keys are deterministic in either extreme timezone', async () => {
    for (const timezone of ['Pacific/Kiritimati', 'Pacific/Pago_Pago']) {
      await db.query('update public.homes set timezone=$1 where id=$2', [timezone,home]);
      await db.query('delete from public.maintenance_tasks where home_id=$1', [home]);
      for (const days of [-400, -1, 0, 7, 30, 31, 90, 91]) {
        await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
          values($1,$2,$3,(now() at time zone $4)::date+$5::int)`, [home,asset,`day ${days}`,timezone,days]);
      }
      const rows = await feed();
      assert.deepEqual(rows.map(r => r.days_remaining), [-400,-1,0,7,30,31,90]);
      assert.deepEqual(rows.map(r => r.priority), ['urgent','urgent','urgent','soon','soon','later','later']);
      assert.deepEqual(await feed(), rows, 'repeat reads never duplicate a source');
      assert.equal(new Set(rows.map(r => `${r.source_kind}:${r.source_id}`)).size, rows.length);
    }
  });
  await t.test('warranties never invent dates; expired and distant coverage are excluded', async () => {
    for (const days of [-1,0,7,30,90,91]) {
      await db.query(`insert into public.warranties(home_id,asset_id,coverage_scope,term_kind,end_date)
        select $1,$2,$3,'fixed',(now() at time zone timezone)::date+$4::int from public.homes where id=$1`,
      [home,asset,`coverage ${days}`,days]);
    }
    for (const term of ['unknown','lifetime']) {
      await db.query('insert into public.warranties(home_id,asset_id,coverage_scope,term_kind) values($1,$2,$3,$3)', [home,asset,term]);
    }
    assert.deepEqual((await feed()).filter(r => r.source_kind==='warranty').map(r=>r.days_remaining), [0,7,30,90]);
  });
  await t.test('member and admin can read; viewer, outsider, anon and cross-home calls fail', async () => {
    assert.deepEqual(await feed(3), await feed());
    assert.deepEqual(await feed(5), await feed());
    for (const promise of [feed(4),feed(2),feed(1,other),feed(1,home,'anon')]) {
      await assert.rejects(promise, e=>e.code==='42501');
    }
  });
  await t.test('large feeds are bounded and retain the earliest deadlines', async () => {
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      select $1,$2,'queued '||n,current_date-1000+n from generate_series(1,501) n`, [home,asset]);
    const rows = await feed();
    assert.equal(rows.length, 500);
    assert.deepEqual(await feed(), rows);
    assert.equal(rows[0].title, 'queued 1');
    assert.equal(rows[499].title, 'queued 500');
  });
  await t.test('resolved tasks and retired assets disappear on the next read', async () => {
    await db.query("update public.maintenance_tasks set status='skipped' where home_id=$1", [home]);
    assert.equal((await feed()).some(r=>r.source_kind==='maintenance'), false);
    await db.query("update public.assets set lifecycle='retired' where id=$1", [asset]);
    assert.deepEqual(await feed(), []);
  });
  await t.test('revocation denies even an existing token', async () => {
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2', [home,uid(3)]);
    await assert.rejects(feed(3), e=>e.code==='42501');
  });
});
