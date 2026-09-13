import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

/*
 * HHS-1 against the published contract. The golden vectors in
 * contracts/health-score-v1.json fix the arithmetic; these tests fix the inputs,
 * which is the part a formula document cannot prove.
 */
test('phase 5b home health score HHS-1', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 7000;
  const key = () => uid(sequence++);
  const rpc = async (user, name, args = [], service = false) =>
    as(user, `select public.${name}(${args.map((_, i) => `$${i + 1}`).join(',')}) value`, args,
      service ? 'service_role' : 'authenticated');
  const value = async (...args) => (await rpc(...args))[0].value;
  const deny = (promise, code = '42501') => assert.rejects(promise, error => error.code === code);

  const h1 = await value(1, 'create_home', ['منزل أول', 'owner', key()]);
  const h2 = await value(2, 'create_home', ['منزل ثان', 'owner', key()]);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')",
    [h1, uid(3), uid(4), uid(5)],
  );
  const health = async (user = 1, home = h1) => {
    await rpc(user, 'compute_home_health', [home]);
    return value(user, 'get_home_health', [home]);
  };
  const component = (report, code) => report.components.find(row => row.code === code);

  await t.test('a home with no appliance is not scored, and says why', async () => {
    const report = await health();
    assert.equal(report.score, null);
    assert.equal(report.status, 'insufficient_data');
    assert.equal(Number(report.data_coverage), 0);
    assert.equal(component(report, 'asset_condition').score, null);
  });

  let asset;
  await t.test('one unknown appliance still falls below the coverage threshold', async () => {
    asset = await value(1, 'create_asset', [h1, null, 'air_conditioner', 'مكيف', key()]);
    const report = await health();
    // condition 25 + warranty 15 + alerts 10 + documentation 10 = 60 applicable,
    // and everything unknown scores zero except the alert placeholder.
    assert.equal(Number(report.data_coverage), 0.6);
    assert.equal(report.status, 'partial');
    assert.equal(report.score, 17, 'matches the unknown_facts golden vector');
    assert.equal(component(report, 'safety').score, null);
    assert.deepEqual(component(report, 'safety').reasons, ['no_safety_tasks']);
    assert.deepEqual(component(report, 'asset_condition').reasons, ['condition_unknown']);
  });

  await t.test('a full mark on alerts is labelled as not implemented, not as safe', async () => {
    const report = await health();
    const alerts = component(report, 'critical_alerts');
    assert.equal(Number(alerts.score), 100);
    assert.deepEqual(alerts.reasons, ['alerting_not_implemented']);
  });

  await t.test('recording what is known raises the score deterministically', async () => {
    const revision = (await db.query('select revision from public.assets where id=$1', [asset]))
      .rows[0].revision;
    await rpc(1, 'update_asset', [h1, asset, null, null, null, null, 'good', null, revision]);
    const report = await health();
    assert.equal(Number(component(report, 'asset_condition').score), 100);
    // condition 100, warranty 0, alerts 100, documentation 0 over 60 applicable.
    assert.equal(report.score, 58);
    assert.equal(component(report, 'asset_condition').missing_count, 0);
  });

  await t.test('"no warranty" is a complete answer; silence is not', async () => {
    assert.equal(Number(component(await health(), 'warranty').score), 0);
    const revision = (await db.query('select revision from public.assets where id=$1', [asset]))
      .rows[0].revision;
    await rpc(4, 'set_asset_warranty_status', [h1, asset, 'no_warranty', revision]);
    const report = await health();
    assert.equal(Number(component(report, 'warranty').score), 100);
    assert.equal(component(report, 'warranty').missing_count, 0);
    // condition 100, warranty 100, alerts 100, documentation 0 over 60.
    assert.equal(report.score, 83);
    assert.equal(
      (await db.query('select warranty_status_verified_at from public.assets where id=$1', [asset]))
        .rows[0].warranty_status_verified_at !== null,
      true,
      'the timestamp is the server’s, not the client’s',
    );
  });

  await t.test('the same inputs always produce the same snapshot', async () => {
    const first = await value(1, 'compute_home_health', [h1]);
    const second = await value(1, 'compute_home_health', [h1]);
    assert.equal(first, second, 'no second snapshot for an unchanged home');
    assert.equal((await db.query(
      'select count(*)::int as n from public.health_score_snapshots where home_id=$1 and source_revision=(select data_revision from public.homes where id=$1)',
      [h1])).rows[0].n, 1);
  });

  await t.test('a change to the home makes the stored snapshot stale', async () => {
    const before = await value(1, 'get_home_health', [h1]);
    assert.equal(before.stale, false);
    await value(1, 'create_asset', [h1, null, 'tv', 'تلفاز', key()]);
    const after = await value(1, 'get_home_health', [h1]);
    assert.equal(after.stale, true, 'the snapshot no longer matches the data it came from');
    assert.equal(after.score, before.score, 'reading never recomputes');
  });

  await t.test('maintenance counts on-time work, and late or skipped work as missed', async () => {
    const fresh = await value(1, 'create_home', ['منزل الصيانة', 'owner', key()]);
    const target = await value(1, 'create_asset', [fresh, null, 'filter', 'فلتر', key()]);
    const today = (await db.query('select current_date::text as d')).rows[0].d;
    const onTime = await value(1, 'create_manual_task', [fresh, target, 'في الموعد', today, false, key()]);
    const late = await value(1, 'create_manual_task', [fresh, target, 'متأخرة', today, false, key()]);
    const skipped = await value(1, 'create_manual_task', [fresh, target, 'متخطاة', today, false, key()]);

    const revisionOf = async id => (await db.query(
      'select revision from public.maintenance_tasks where id=$1', [id])).rows[0].revision;
    await rpc(1, 'complete_task', [fresh, onTime, today, null, null, await revisionOf(onTime), key()]);
    // Recorded as performed after its due date: completed, but not on time.
    const yesterday = (await db.query("select (current_date-1)::text as d")).rows[0].d;
    await db.query("update public.maintenance_tasks set due_on=$1 where id=$2", [yesterday, late]);
    await rpc(1, 'complete_task', [fresh, late, today, null, null, await revisionOf(late), key()]);
    await rpc(1, 'skip_task', [fresh, skipped, 'غير مستخدم', await revisionOf(skipped), key()]);

    await rpc(1, 'compute_home_health', [fresh]);
    const report = await value(1, 'get_home_health', [fresh]);
    const stored = (await db.query(
      'select numerator, denominator from public.health_score_components where snapshot_id=(select id from public.health_score_snapshots where home_id=$1 order by computed_at desc limit 1) and component_code=$2',
      [fresh, 'maintenance'])).rows[0];
    assert.equal(Number(stored.denominator), 3, 'three eligible tasks');
    assert.equal(Number(stored.numerator), 100, 'one on-time completion');
    assert.equal(Number(component(report, 'maintenance').score).toFixed(3), '33.333');
  });

  await t.test('an overdue task older than the window still counts against the home', async () => {
    const fresh = await value(1, 'create_home', ['منزل الإهمال', 'owner', key()]);
    const target = await value(1, 'create_asset', [fresh, null, 'filter', 'فلتر', key()]);
    const task = await value(1, 'create_manual_task',
      [fresh, target, 'مهملة', (await db.query('select current_date::text as d')).rows[0].d, false, key()]);
    await db.query("update public.maintenance_tasks set due_on=current_date-400 where id=$1", [task]);
    await rpc(1, 'compute_home_health', [fresh]);
    const report = await value(1, 'get_home_health', [fresh]);
    assert.equal(Number(component(report, 'maintenance').score), 0,
      'old neglect does not age out of the window');
  });

  await t.test('a replaced appliance leaves the denominator but keeps its history', async () => {
    const fresh = await value(1, 'create_home', ['منزل الاستبدال', 'owner', key()]);
    const old = await value(1, 'create_asset', [fresh, null, 'tv', 'قديم', key()]);
    const replacement = await value(1, 'create_asset', [fresh, null, 'tv', 'جديد', key()]);
    const revision = (await db.query('select revision from public.assets where id=$1', [old]))
      .rows[0].revision;
    await rpc(1, 'replace_asset', [fresh, old, replacement, revision]);
    await rpc(1, 'compute_home_health', [fresh]);
    const report = await value(1, 'get_home_health', [fresh]);
    const stored = (await db.query(
      'select denominator from public.health_score_components where snapshot_id=(select id from public.health_score_snapshots where home_id=$1 order by computed_at desc limit 1) and component_code=$2',
      [fresh, 'asset_condition'])).rows[0];
    assert.equal(Number(stored.denominator), 1, 'only the active appliance is measured');
  });

  await t.test('a viewer reads no score, and no client writes one', async () => {
    assert.equal(await value(5, 'get_home_health', [h1]), null);
    await deny(rpc(5, 'compute_home_health', [h1]));
    assert.deepEqual(await as(5, 'select * from public.health_score_snapshots'), []);
    await deny(as(1,
      "insert into public.health_score_snapshots(home_id,source_revision,as_of,score,data_coverage,calculation_status) values($1,1,current_date,100,1,'scored')",
      [h1]));
    await deny(as(1, 'update public.health_score_snapshots set score=100 where home_id=$1', [h1]));
    await deny(as(1, 'delete from public.health_score_components where home_id=$1', [h1]));
  });

  await t.test('a member may refresh, and another home is never reachable', async () => {
    assert.ok(await value(4, 'compute_home_health', [h1]));
    await deny(rpc(2, 'compute_home_health', [h1]));
    assert.equal(await value(2, 'get_home_health', [h1]), null);
    assert.equal(await value(1, 'get_home_health', [h2]), null);
  });

  await t.test('calendar rollover invalidates an unchanged snapshot and refresh repairs it', async () => {
    const fresh = await value(1, 'create_home', ['منزل اليوم', 'owner', key()]);
    await db.query("update public.homes set timezone='Pacific/Kiritimati' where id=$1", [fresh]);
    const snapshot = await value(1, 'compute_home_health', [fresh]);
    assert.equal((await value(1, 'get_home_health', [fresh])).stale, false);
    // Simulate the persisted previous-day snapshot, without changing home data.
    await db.query('update public.health_score_snapshots set as_of=as_of-1 where id=$1', [snapshot]);
    assert.equal((await value(1, 'get_home_health', [fresh])).stale, true);
    const next = await value(1, 'compute_home_health', [fresh]);
    assert.notEqual(next, snapshot);
    assert.equal((await value(1, 'get_home_health', [fresh])).stale, false);
  });

  await t.test('a component cannot be assigned to another home even by a server writer', async () => {
    const snapshot = await value(1, 'compute_home_health', [h1]);
    await assert.rejects(db.query(
      'update public.health_score_components set home_id=$1 where snapshot_id=$2',
      [h2, snapshot]), error => error.code === '23503');
  });

  await t.test('the stored version is the published contract version', async () => {
    const rows = (await db.query(
      'select distinct health_score_version from public.health_score_snapshots')).rows;
    assert.deepEqual(rows, [{health_score_version: 'HHS-1'}]);
    const weights = (await db.query(
      'select component_code, weight from public.health_score_components where snapshot_id=(select id from public.health_score_snapshots where home_id=$1 limit 1) order by component_code',
      [h1])).rows;
    assert.deepEqual(weights, [
      {component_code: 'asset_condition', weight: 25},
      {component_code: 'critical_alerts', weight: 10},
      {component_code: 'documentation', weight: 10},
      {component_code: 'maintenance', weight: 25},
      {component_code: 'safety', weight: 15},
      {component_code: 'warranty', weight: 15},
    ]);
  });
});
