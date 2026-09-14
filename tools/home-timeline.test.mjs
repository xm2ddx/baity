import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('home timeline: one ordered read of maintenance and expenses, by role', async (t) => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  const value = async (user, fn, args = [], role = 'authenticated') =>
    (await as(user, `select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(',')}) v`, args, role))[0].v;
  const timeline = (user, args = []) =>
    value(user, 'list_home_timeline', args);
  const denied = (promise, code = '42501') => assert.rejects(promise, (e) => e.code === code);

  const home = await value(1, 'create_home', ['بيت السجل', 'owner', uid(8001)]);
  const other = await value(2, 'create_home', ['بيت آخر', 'owner', uid(8002)]);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'MEMBER'),($1,$3,'VIEWER')",
    [home, uid(3), uid(4)],
  );
  const room = await value(1, 'create_room', [home, 'الصالة', null, uid(8003)]);
  const asset = await value(1, 'create_asset', [home, room, 'other', 'مكيف الصالة', uid(8004)]);
  const task = await value(1, 'create_manual_task', [home, asset, 'تنظيف الفلتر', '2026-09-01', false, uid(8005)]);
  await value(1, 'complete_task', [home, task, '2026-09-01', null, null, 1, uid(8006)]);
  await value(1, 'save_expense',
    [home, asset, null, '450.00', 'SAR', '2026-09-03', 'maintenance', null, null, null, uid(8007)]);
  await value(1, 'save_expense',
    [home, null, null, '1250.00', 'SAR', '2026-08-20', 'purchase', null, null, null, uid(8008)]);

  await t.test('newest first, with the asset and task names and exact money', async () => {
    const rows = await timeline(1, [home]);
    assert.deepEqual(rows.map((r) => [r.kind, r.subkind, r.occurred_on]), [
      ['expense', 'maintenance', '2026-09-03'],
      ['maintenance', 'completed', '2026-09-01'],
      ['expense', 'purchase', '2026-08-20'],
    ]);
    assert.equal(rows[0].asset_name, 'مكيف الصالة');
    assert.equal(rows[0].amount, '450.0000');
    assert.equal(rows[0].currency_code, 'SAR');
    assert.equal(rows[1].title, 'تنظيف الفلتر');
    assert.equal(rows[2].asset_name, null);
  });

  await t.test('a member reads it; a viewer and an outsider do not', async () => {
    assert.equal((await timeline(3, [home])).length, 3);
    await denied(timeline(4, [home]));
    await denied(timeline(2, [home]));
    assert.deepEqual(await timeline(2, [other]), []);
  });

  await t.test('the cursor pages without repeating or skipping', async () => {
    const first = await timeline(1, [home, null, null, null, 2]);
    assert.equal(first.length, 2);
    const last = first.at(-1);
    const second = await timeline(1, [home, last.occurred_on, last.sort_key, last.source_id, 2]);
    assert.deepEqual(second.map((r) => r.subkind), ['purchase']);
    const all = [...first, ...second].map((r) => r.source_id);
    assert.equal(new Set(all).size, 3);
  });

  await t.test('bounds and a half cursor are refused', async () => {
    await denied(timeline(1, [home, null, null, null, 0]), '22023');
    await denied(timeline(1, [home, null, null, null, 201]), '22023');
    await denied(timeline(1, [home, '2026-09-01', null, null, 10]), '22023');
  });
});
