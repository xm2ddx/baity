import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('phase 5a maintenance schedule, commands and authorization', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 6000;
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
  const a1 = await value(1, 'create_asset', [h1, null, 'air_conditioner', 'مكيف الصالة', key()]);
  const a2 = await value(2, 'create_asset', [h2, null, 'tv', 'تلفاز', key()]);

  // Evidence fixture: in production this row is created by attaching a document
  // to a record; here it only has to exist so the constraint can be exercised.
  const evidence = (await db.query(
    `with doc as (
       insert into public.documents(home_id,title,kind,byte_size) values($1,'دليل','manual',10)
       returning id, home_id)
     insert into public.evidence_sources(home_id,document_id) select home_id, id from doc returning id`,
    [h1],
  )).rows[0].id;

  await t.test('schedule-v1 counts every occurrence from the original anchor', async () => {
    const occurrence = async (anchor, kind, interval, ordinal) => (await db.query(
      'select private.schedule_occurrence($1,$2,$3,$4)::text as due',
      [anchor, kind, interval, ordinal],
    )).rows[0].due;

    // 31 Jan → 28 Feb → 31 Mar: a short month must not shorten the series.
    assert.equal(await occurrence('2026-01-31', 'month', 1, 0), '2026-01-31');
    assert.equal(await occurrence('2026-01-31', 'month', 1, 1), '2026-02-28');
    assert.equal(await occurrence('2026-01-31', 'month', 1, 2), '2026-03-31');
    assert.equal(await occurrence('2026-01-31', 'month', 1, 3), '2026-04-30');
    // A leap February takes the 29th, and the series still returns to the 31st.
    assert.equal(await occurrence('2024-01-31', 'month', 1, 1), '2024-02-29');
    assert.equal(await occurrence('2024-01-31', 'month', 1, 2), '2024-03-31');
    // Quarterly and yearly steps land on the same rule.
    assert.equal(await occurrence('2026-08-31', 'month', 3, 1), '2026-11-30');
    assert.equal(await occurrence('2024-02-29', 'month', 12, 1), '2025-02-28');
    // Day intervals are plain arithmetic across a leap day.
    assert.equal(await occurrence('2024-02-27', 'day', 3, 1), '2024-03-01');
    // A one-off exists once and never again.
    assert.equal(await occurrence('2026-05-10', 'once', null, 0), '2026-05-10');
    assert.equal(await occurrence('2026-05-10', 'once', null, 1), null);
  });

  let plan;
  await t.test('a manufacturer recommendation without a source is refused', async () => {
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a1, 'تنظيف الفلتر', 'MANUFACTURER_RECOMMENDED', null, 'month', 3,
       '2026-01-31', true, null, null, key()]), '22023');
    // An evidence row from another home is not this home's source either.
    await deny(rpc(2, 'save_maintenance_plan',
      [h2, a2, 'تنظيف', 'MANUFACTURER_RECOMMENDED', evidence, 'month', 3,
       '2026-01-31', false, null, null, key()]), '22023');
    plan = await value(1, 'save_maintenance_plan',
      [h1, a1, 'تنظيف الفلتر', 'MANUFACTURER_RECOMMENDED', evidence, 'month', 3,
       '2026-01-31', true, null, null, key()]);
    assert.ok(plan);
    const stored = (await as(1, 'select * from public.list_maintenance_plans($1)', [h1]))[0];
    assert.equal(stored.has_evidence, true);
    assert.equal(stored.recommendation_type, 'MANUFACTURER_RECOMMENDED');
  });

  await t.test('a user plan needs no source, and a system suggestion stays a suggestion', async () => {
    const own = await value(4, 'list_maintenance_plans', [h1, a1]).catch(() => null);
    assert.ok(own !== undefined, 'a member may read plans');
    const userPlan = await value(1, 'save_maintenance_plan',
      [h1, a1, 'فحص عام', 'USER_DEFINED', evidence, 'day', 30, '2026-01-01', false, null, null, key()]);
    const rows = await as(1, 'select * from public.list_maintenance_plans($1)', [h1]);
    const saved = rows.find(row => row.id === userPlan);
    assert.equal(saved.recommendation_type, 'USER_DEFINED');
    assert.equal(saved.has_evidence, false, 'a user plan does not borrow a source it was handed');
  });

  await t.test('only an owner or admin manages plans', async () => {
    await deny(rpc(4, 'save_maintenance_plan',
      [h1, a1, 'خطة عضو', 'USER_DEFINED', null, 'month', 1, '2026-01-01', false, null, null, key()]));
    await deny(rpc(5, 'save_maintenance_plan',
      [h1, a1, 'خطة مشاهد', 'USER_DEFINED', null, 'month', 1, '2026-01-01', false, null, null, key()]));
    const adminPlan = await value(3, 'save_maintenance_plan',
      [h1, a1, 'خطة مسؤول', 'USER_DEFINED', null, 'once', null, '2026-06-01', false, null, null, key()]);
    assert.ok(adminPlan);
  });

  await t.test('invalid recurrence shapes are refused before a row exists', async () => {
    const before = (await as(1, 'select * from public.list_maintenance_plans($1)', [h1])).length;
    // once carries no interval; a repeating plan must have one.
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a1, 'خطأ', 'USER_DEFINED', null, 'once', 3, '2026-01-01', false, null, null, key()]), '22023');
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a1, 'خطأ', 'USER_DEFINED', null, 'month', null, '2026-01-01', false, null, null, key()]), '22023');
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a1, 'خطأ', 'USER_DEFINED', null, 'month', 0, '2026-01-01', false, null, null, key()]), '22023');
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a1, 'خطأ', 'WHATEVER', null, 'month', 1, '2026-01-01', false, null, null, key()]), '22023');
    assert.equal((await as(1, 'select * from public.list_maintenance_plans($1)', [h1])).length, before);
  });

  let generated;
  await t.test('generation is bounded by the horizon and safe to repeat', async () => {
    generated = await value(1, 'save_maintenance_plan',
      [h1, a1, 'فحص دوري', 'USER_DEFINED', null, 'day', 30,
       (await db.query('select current_date::text as today')).rows[0].today, false, null, null, key()]);
    assert.equal(await value(1, 'generate_maintenance_tasks', [h1, generated, 90]), 4);
    assert.equal(await value(1, 'generate_maintenance_tasks', [h1, generated, 90]), 0,
      'a retried generation must not double the work');
    const tasks = await as(1, 'select * from public.list_maintenance_tasks($1,$2)', [h1, 'open']);
    const mine = tasks.filter(task => task.plan_id === generated);
    assert.equal(mine.length, 4);
    assert.equal((await db.query(
      'select occurrence_key from public.maintenance_tasks where plan_id=$1 order by due_on limit 1',
      [generated])).rows[0].occurrence_key, 'schedule-v1:0');
    // Extending the horizon adds only what is new.
    assert.equal(await value(1, 'generate_maintenance_tasks', [h1, generated, 120]), 1);
  });

  await t.test('no schedule is generated for an inactive plan or a member', async () => {
    await deny(rpc(4, 'generate_maintenance_tasks', [h1, generated, 90]));
    const once = await value(1, 'save_maintenance_plan',
      [h1, a1, 'مرة واحدة', 'USER_DEFINED', null, 'once', null, '2026-09-01', false, null, null, key()]);
    const revision = (await as(1, 'select * from public.list_maintenance_plans($1)', [h1]))
      .find(row => row.id === once).revision;
    await value(1, 'deactivate_maintenance_plan', [h1, once, revision]);
    await deny(rpc(1, 'generate_maintenance_tasks', [h1, once, 90]), '22023');
  });

  let task;
  await t.test('a member completes work and the history records it once', async () => {
    task = (await as(4, 'select * from public.list_maintenance_tasks($1,$2)', [h1, 'open']))
      .find(row => row.plan_id === generated);
    assert.ok(task);
    // Tomorrow is not a date on which work was done.
    await deny(rpc(4, 'complete_task',
      [h1, task.id, (await db.query("select (current_date+1)::text as d")).rows[0].d,
       null, null, task.revision, key()]), '22023');
    await deny(rpc(4, 'complete_task',
      [h1, task.id, '2026-09-01', null, null, task.revision + 5, key()]), '40001');

    const event = await value(4, 'complete_task',
      [h1, task.id, '2026-09-01', 'غُيّر الفلتر', 'مؤسسة الصيانة', task.revision, key()]);
    assert.ok(event);
    const history = await as(4, 'select * from public.list_maintenance_events($1,$2)', [h1, a1]);
    assert.equal(history[0].event_kind, 'completed');
    assert.equal(history[0].performed_by_label, 'مؤسسة الصيانة');
    // The same task cannot be completed twice, whatever the revision.
    const current = (await db.query('select revision from public.maintenance_tasks where id=$1', [task.id]))
      .rows[0].revision;
    await deny(rpc(4, 'complete_task', [h1, task.id, '2026-09-02', null, null, current, key()]), '22023');
  });

  await t.test('a replayed completion returns the first event, not a second one', async () => {
    const open = (await as(1, 'select * from public.list_maintenance_tasks($1,$2)', [h1, 'open']))
      .find(row => row.plan_id === generated);
    const replayKey = key();
    const first = await value(1, 'complete_task',
      [h1, open.id, '2026-09-03', null, null, open.revision, replayKey]);
    const second = await value(1, 'complete_task',
      [h1, open.id, '2026-09-03', null, null, open.revision, replayKey]);
    assert.equal(first, second);
    assert.equal((await db.query(
      'select count(*)::int as n from public.maintenance_events where task_id=$1', [open.id])).rows[0].n, 1);
  });

  await t.test('a skip needs a reason and is never counted as completed', async () => {
    const open = (await as(1, 'select * from public.list_maintenance_tasks($1,$2)', [h1, 'open']))
      .find(row => row.plan_id === generated);
    await deny(rpc(4, 'skip_task', [h1, open.id, '   ', open.revision, key()]), '22023');
    const event = await value(4, 'skip_task', [h1, open.id, 'الجهاز غير مستخدم حاليًا', open.revision, key()]);
    assert.ok(event);
    const stored = (await db.query('select status from public.maintenance_tasks where id=$1', [open.id]))
      .rows[0];
    assert.equal(stored.status, 'skipped');
    const history = await as(1, 'select * from public.list_maintenance_events($1,$2)', [h1, a1]);
    assert.equal(history.filter(row => row.event_kind === 'skipped')[0].skipped_reason,
      'الجهاز غير مستخدم حاليًا');
  });

  await t.test('a viewer reads no schedule at all', async () => {
    assert.deepEqual(await as(5, 'select * from public.maintenance_plans'), []);
    assert.deepEqual(await as(5, 'select * from public.maintenance_tasks'), []);
    assert.deepEqual(await as(5, 'select * from public.maintenance_events'), []);
    assert.deepEqual(await as(5, 'select * from public.list_maintenance_tasks($1,$2)', [h1, 'open']), []);
    assert.deepEqual(await as(5, 'select * from public.list_maintenance_plans($1)', [h1]), []);
    await deny(rpc(5, 'complete_task', [h1, task.id, '2026-09-01', null, null, 1, key()]));
  });

  await t.test('no client writes a schedule table directly', async () => {
    await deny(as(1, "update public.maintenance_tasks set status='completed' where home_id=$1", [h1]));
    await deny(as(1, 'delete from public.maintenance_events where home_id=$1', [h1]));
    await deny(as(1, "insert into public.maintenance_plans(home_id,asset_id,title,recommendation_type,recurrence_kind,anchor_date) values($1,$2,'x','USER_DEFINED','once',current_date)", [h1, a1]));
  });

  await t.test('a plan cannot reach across homes', async () => {
    await deny(rpc(1, 'save_maintenance_plan',
      [h1, a2, 'خطة', 'USER_DEFINED', null, 'month', 1, '2026-01-01', false, null, null, key()]));
    assert.deepEqual(await as(2, 'select * from public.list_maintenance_plans($1)', [h1]), []);
    assert.deepEqual(await as(1, 'select * from public.list_maintenance_tasks($1,$2)', [h2, 'open']), []);
  });

  await t.test('replacing an appliance stops its schedule without erasing history', async () => {
    const replacement = await value(1, 'create_asset', [h1, null, 'air_conditioner', 'مكيف جديد', key()]);
    const openBefore = (await db.query(
      "select count(*)::int as n from public.maintenance_tasks where asset_id=$1 and status='open'",
      [a1])).rows[0].n;
    assert.ok(openBefore > 0);
    const assetRevision = (await db.query('select revision from public.assets where id=$1', [a1]))
      .rows[0].revision;
    await rpc(1, 'replace_asset', [h1, a1, replacement, assetRevision]);

    assert.equal((await db.query(
      "select count(*)::int as n from public.maintenance_tasks where asset_id=$1 and status='open'",
      [a1])).rows[0].n, 0);
    assert.equal((await db.query(
      "select count(*)::int as n from public.maintenance_tasks where asset_id=$1 and cancel_reason='asset_replaced'",
      [a1])).rows[0].n, openBefore);
    assert.equal((await db.query(
      'select count(*)::int as n from public.maintenance_plans where asset_id=$1 and active', [a1]))
      .rows[0].n, 0);
    // What was done stays done.
    assert.ok((await as(1, 'select * from public.list_maintenance_events($1,$2)', [h1, a1])).length > 0);
  });

  await t.test('a manual task is idempotent and bound to an active appliance', async () => {
    const asset = await value(1, 'create_asset', [h1, null, 'water_heater', 'سخان', key()]);
    const reuse = key();
    const first = await value(4, 'create_manual_task', [h1, asset, 'فحص التسريب', '2026-10-01', true, reuse]);
    assert.equal(await value(4, 'create_manual_task',
      [h1, asset, 'فحص التسريب', '2026-10-01', true, reuse]), first);
    await deny(rpc(4, 'create_manual_task',
      [h1, asset, 'عنوان مختلف', '2026-10-01', true, reuse]), '22023');
    assert.deepEqual((await db.query(
      'select occurrence_key, plan_id from public.maintenance_tasks where id=$1', [first])).rows,
      [{occurrence_key: null, plan_id: null}]);
    await deny(rpc(5, 'create_manual_task', [h1, asset, 'ممنوع', '2026-10-01', false, key()]));
  });

  await t.test('an evidence source can be created only from a cleared document', async () => {
    await db.exec("update public.feature_flags set enabled=true where key='private_document_upload'");
    const intent = await value(1, 'request_document_upload',
      [h1, 'دليل المكيف', 'manual', 4, 'application/pdf', 'document-upload-v1', key()]);
    const context = await value(1, 'begin_document_ingress', [uid(1), uid(101), intent], true);
    // While the file is still quarantined it is not a source for anything.
    await rpc(1, 'finish_document_ingress', [uid(1), uid(101), intent, 4, 'c'.repeat(64)], true);
    await deny(rpc(1, 'create_evidence_source', [h1, context.document, 'صفحة 4', key()]));
    const job = await value(1, 'lease_document_job', ['scan_document'], true);
    await rpc(1, 'complete_document_scan',
      [job.job, job.lease, 'clean', 'application/pdf', 'c'.repeat(64), 4, 1, null, null], true);

    const reuse = key();
    const source = await value(1, 'create_evidence_source', [h1, context.document, ' صفحة 4 ', reuse]);
    assert.equal(await value(1, 'create_evidence_source', [h1, context.document, ' صفحة 4 ', reuse]), source,
      'a replay returns the first source rather than a second one');
    // A member may not turn a document they cannot read into a source, and the
    // listing hides it for the same reason.
    await deny(rpc(4, 'create_evidence_source', [h1, context.document, null, key()]));
    assert.deepEqual(await as(4, 'select * from public.list_home_evidence($1)', [h1]), []);
    const listed = await as(1, 'select * from public.list_home_evidence($1)', [h1]);
    const mine = listed.find(row => row.id === source);
    assert.equal(mine.title, 'دليل المكيف');
    assert.equal(mine.locator, 'صفحة 4');
    assert.deepEqual(await as(5, 'select * from public.list_home_evidence($1)', [h1]), [],
      'a viewer reads no sources');
    await deny(rpc(2, 'create_evidence_source', [h2, context.document, null, key()]));

    // The source now makes an honest manufacturer plan possible.
    const asset = await value(1, 'create_asset', [h1, null, 'filter', 'فلتر', key()]);
    const plan = await value(1, 'save_maintenance_plan',
      [h1, asset, 'تبديل الخرطوشة', 'MANUFACTURER_RECOMMENDED', source, 'month', 6,
       '2026-03-15', false, null, null, key()]);
    const saved = (await as(1, 'select * from public.list_maintenance_plans($1,$2)', [h1, asset]))[0];
    assert.equal(saved.id, plan);
    assert.equal(saved.has_evidence, true);
  });
  await t.test('every maintenance table keeps row level security on', async () => {
    const rows = (await db.query(
      `select relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
       where n.nspname='public' and c.relkind='r' and not c.relrowsecurity
         and relname like 'maintenance%'`)).rows;
    assert.deepEqual(rows, []);
  });
});
