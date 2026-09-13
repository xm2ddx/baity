import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('phase 7a inspection reports snapshot rooms and stay fixed once finalized', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 9500;
  const key = () => uid(sequence++);
  const call = async (user, name, args = []) =>
    (await as(user, `select public.${name}(${args.map((_, i) => `$${i + 1}`).join(',')}) as v`,
      args, 'authenticated'))[0].v;
  const deny = (promise, code = '42501') => assert.rejects(promise, error => error.code === code);

  // uid(1) owner, uid(3) admin, uid(4) member, uid(5) viewer of h1; uid(2) owns h2; uid(6) is a stranger.
  const h1 = await call(1, 'create_home', ['منزل أول', 'owner', key()]);
  const h2 = await call(2, 'create_home', ['منزل ثان', 'owner', key()]);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')",
    [h1, uid(3), uid(4), uid(5)],
  );
  const room = async (home, name, sort) => (await db.query(
    'insert into public.rooms(home_id,name,sort_order) values($1,$2,$3) returning id',
    [home, name, sort])).rows[0].id;
  await room(h1, 'المطبخ', 20);
  await room(h1, 'الصالة', 10);
  const bedroom = await room(h1, 'غرفة النوم', 30);
  const foreignRoom = await room(h2, 'غرفة', 10);
  const report = (user, id, home = h1) => call(user, 'get_inspection_report', [home, id]);

  let moveIn;
  await t.test('a draft snapshots every room, and nothing starts as good', async () => {
    const startKey = key();
    moveIn = await call(1, 'start_inspection', [h1, 'move_in', null, startKey]);
    assert.equal(await call(1, 'start_inspection', [h1, 'move_in', null, startKey]), moveIn,
      'a retried start returns the same report');
    await deny(call(1, 'start_inspection', [h1, 'periodic', null, startKey]), '22023');
    await deny(call(1, 'start_inspection', [h1, 'inventory', null, key()]), '22023');

    const draft = await report(1, moveIn);
    assert.equal(draft.state, 'draft');
    assert.equal(draft.can_edit, true);
    assert.deepEqual(draft.items.map(i => i.room_name), ['الصالة', 'المطبخ', 'غرفة النوم']);
    assert.equal(draft.items.every(i => i.condition === 'not_inspected'), true);
  });

  await t.test('a room added later joins only when added explicitly', async () => {
    const garden = await room(h1, 'الحديقة', 40);
    assert.equal((await report(1, moveIn)).items.length, 3, 'the snapshot did not change by itself');
    const addKey = key();
    const item = await call(1, 'add_inspection_item', [h1, moveIn, garden, null, addKey]);
    assert.equal(await call(1, 'add_inspection_item', [h1, moveIn, garden, null, addKey]), item);
    await deny(call(1, 'add_inspection_item', [h1, moveIn, garden, null, key()]), '22023');
    await deny(call(1, 'add_inspection_item', [h1, moveIn, foreignRoom, null, key()]));
    const foreignAsset = await call(2, 'create_asset', [h2, null, 'tv', 'تلفاز', key()]);
    await deny(call(1, 'add_inspection_item', [h1, moveIn, garden, foreignAsset, key()]));
    const items = (await report(1, moveIn)).items;
    assert.equal(items.length, 4);
    assert.equal(items.at(-1).room_name, 'الحديقة');
  });

  await t.test('readings are exact decimal text and counts cannot be negative', async () => {
    assert.equal(Number(await call(1, 'update_inspection_report',
      [h1, moveIn, '12345.5', '678.125', 3, 2, '  تسليم المفاتيح عند الباب  ', 1])), 2);
    const saved = await report(1, moveIn);
    assert.equal(saved.electricity_reading_kwh, '12345.500');
    assert.equal(saved.water_reading_m3, '678.125');
    assert.equal(saved.keys_count, 3);
    assert.equal(saved.notes, 'تسليم المفاتيح عند الباب');
    for (const reading of ['-1', '1.2345', '1e3', '١٢', 'abc', '1,5']) {
      await deny(call(1, 'update_inspection_report', [h1, moveIn, reading, null, 3, 2, null, 2]), '22023');
    }
    await deny(call(1, 'update_inspection_report', [h1, moveIn, null, null, -1, 2, null, 2]), '22023');
    await deny(call(1, 'update_inspection_report', [h1, moveIn, '1', null, 3, 2, null, 1]), '40001');
    assert.equal(Number(await call(1, 'update_inspection_report',
      [h1, moveIn, '12345.5', '678.125', 3, 2, 'تسليم المفاتيح عند الباب', 1])), 2,
    'retrying an update that already landed reports success');
    assert.equal((await report(1, moveIn)).revision, 2);
  });

  await t.test('conditions are revision-checked and never cross reports or homes', async () => {
    const [first] = (await report(1, moveIn)).items;
    assert.equal(Number(await call(1, 'update_inspection_item',
      [h1, moveIn, first.id, 'minor_damage', 'خدش في الجدار', 1])), 2);
    assert.equal(Number(await call(1, 'update_inspection_item',
      [h1, moveIn, first.id, 'minor_damage', 'خدش في الجدار', 1])), 2, 'same content, retried');
    await deny(call(1, 'update_inspection_item', [h1, moveIn, first.id, 'good', null, 1]), '40001');
    await deny(call(1, 'update_inspection_item', [h1, moveIn, first.id, 'excellent', null, 2]), '22023');
    await deny(call(1, 'update_inspection_item', [h1, moveIn, first.id, 'good', 'ن'.repeat(2001), 2]), '22023');

    const theirs = await call(2, 'start_inspection', [h2, 'periodic', null, key()]);
    const theirItem = (await report(2, theirs, h2)).items[0];
    await deny(call(1, 'update_inspection_item', [h1, moveIn, theirItem.id, 'good', null, 1]));
    await deny(call(2, 'update_inspection_item', [h2, theirs, first.id, 'good', null, 2]));
  });

  let memberDraft;
  await t.test('members keep their own reports; viewers and strangers see nothing', async () => {
    memberDraft = await call(4, 'start_inspection', [h1, 'periodic', null, key()]);
    assert.notEqual(await report(1, memberDraft), null, 'the owner reads a member report');
    assert.equal(await report(4, moveIn), null, 'a member does not read the owner report');
    const mine = await call(4, 'list_inspection_reports', [h1]);
    assert.deepEqual(mine.map(r => r.id), [memberDraft]);
    assert.equal(mine[0].created_by_me, true);
    await deny(call(4, 'update_inspection_report', [h1, moveIn, null, null, null, null, null, 2]));

    for (const outsider of [5, 6]) {
      assert.equal(await call(outsider, 'list_inspection_reports', [h1]), null);
      assert.equal(await report(outsider, moveIn), null);
      await deny(call(outsider, 'start_inspection', [h1, 'periodic', null, key()]));
    }
    await deny(as(1, 'select * from public.inspection_reports'));
    await deny(as(1, 'select * from public.inspection_items'));
  });

  await t.test('an empty report cannot be finalized', async () => {
    const h3 = await call(6, 'create_home', ['منزل بلا غرف', 'owner', key()]);
    const empty = await call(6, 'start_inspection', [h3, 'periodic', null, key()]);
    assert.deepEqual((await call(6, 'get_inspection_report', [h3, empty])).items, []);
    await deny(call(6, 'finalize_inspection', [h3, empty, 1]), '22023');
  });

  let finalizedAt;
  await t.test('a finalized report cannot change, even outside the commands', async () => {
    const revision = (await report(1, moveIn)).revision;
    await deny(call(1, 'finalize_inspection', [h1, moveIn, revision - 1]), '40001');
    finalizedAt = await call(1, 'finalize_inspection', [h1, moveIn, revision]);
    assert.ok(finalizedAt);
    assert.equal(String(await call(1, 'finalize_inspection', [h1, moveIn, revision])), String(finalizedAt),
      'a retried finalisation gets the same server time');

    const closed = await report(1, moveIn);
    assert.equal(closed.state, 'finalized');
    assert.equal(closed.can_edit, false);
    assert.equal(closed.can_correct, true);
    const [first] = closed.items;
    await deny(call(1, 'update_inspection_report', [h1, moveIn, '1', null, null, null, null, closed.revision]), '22023');
    await deny(call(1, 'update_inspection_item', [h1, moveIn, first.id, 'good', null, first.revision]), '22023');
    await deny(call(1, 'add_inspection_item', [h1, moveIn, bedroom, null, key()]), '22023');
    await deny(call(1, 'delete_inspection_draft', [h1, moveIn, closed.revision]), '22023');

    // Even a direct write by the database owner is refused.
    await deny(db.query("update public.inspection_items set condition='good' where report_id=$1", [moveIn]), '22023');
    await deny(db.query("update public.inspection_reports set notes='مُعدَّل' where id=$1", [moveIn]), '22023');
    await deny(db.query('delete from public.inspection_reports where id=$1', [moveIn]), '22023');
    await deny(db.query(
      "insert into public.inspection_items(home_id,report_id,room_name) values($1,$2,'مضافة')", [h1, moveIn]), '22023');

    const listed = (await call(1, 'list_inspection_reports', [h1])).find(r => r.id === moveIn);
    assert.equal(listed.items, 4);
    assert.equal(listed.damaged, 1);
    assert.equal(listed.not_inspected, 3);
  });

  await t.test('deleting a room later keeps the finalized record readable', async () => {
    await db.query('delete from public.rooms where id=$1', [bedroom]);
    const after = await report(1, moveIn);
    const item = after.items.find(i => i.room_name === 'غرفة النوم');
    assert.ok(item, 'the inspected room is still named in the report');
    assert.equal(item.room_id, null);
    assert.equal(after.state, 'finalized');
  });

  await t.test('a correction is a new draft pointing at the unchanged original', async () => {
    await deny(call(4, 'start_inspection_correction', [h1, moveIn, key()]));
    const correctionKey = key();
    const correction = await call(3, 'start_inspection_correction', [h1, moveIn, correctionKey]);
    assert.equal(await call(3, 'start_inspection_correction', [h1, moveIn, correctionKey]), correction);
    const draft = await report(3, correction);
    assert.equal(draft.state, 'draft');
    assert.equal(draft.corrects_report_id, moveIn);
    assert.equal(draft.electricity_reading_kwh, '12345.500');
    assert.equal(draft.items[0].condition, 'minor_damage');
    assert.equal(draft.items[0].notes, 'خدش في الجدار');

    await call(3, 'update_inspection_item', [h1, correction, draft.items[0].id, 'good', 'تبيّن أنه أثر تنظيف', 1]);
    const original = await report(1, moveIn);
    assert.equal(original.items[0].condition, 'minor_damage', 'the original evidence is untouched');
    assert.equal(original.state, 'finalized');
    await deny(call(1, 'start_inspection_correction', [h1, memberDraft, key()]), '22023');
  });

  await t.test('a comparison only points at a finalized report of the same home', async () => {
    const moveOut = await call(1, 'start_inspection', [h1, 'move_out', moveIn, key()]);
    assert.equal((await report(1, moveOut)).compared_report_id, moveIn);
    await deny(call(1, 'start_inspection', [h1, 'move_out', memberDraft, key()]), '22023');
    const theirs = (await call(2, 'list_inspection_reports', [h2]))[0].id;
    await deny(call(1, 'start_inspection', [h1, 'move_out', theirs, key()]));
    await deny(call(4, 'start_inspection', [h1, 'move_out', moveIn, key()]),
      '42501', 'a member cannot compare against a report they may not read');
  });

  await t.test('drafts are discarded by their creator or an admin, not by another member', async () => {
    const ownerDraft = await call(1, 'start_inspection', [h1, 'periodic', null, key()]);
    await deny(call(4, 'delete_inspection_draft', [h1, ownerDraft, 1]));
    await deny(call(4, 'delete_inspection_draft', [h1, memberDraft, 99]), '40001');
    await call(4, 'delete_inspection_draft', [h1, memberDraft, 1]);
    assert.deepEqual(await call(4, 'list_inspection_reports', [h1]), []);
    await call(3, 'delete_inspection_draft', [h1, ownerDraft, 1]);
    assert.equal(await report(1, ownerDraft), null);
  });

  await t.test('removing a membership takes the member reports out of their reach', async () => {
    const kept = await call(4, 'start_inspection', [h1, 'periodic', null, key()]);
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2', [h1, uid(4)]);
    assert.equal(await call(4, 'list_inspection_reports', [h1]), null);
    await deny(call(4, 'update_inspection_report', [h1, kept, null, null, null, null, null, 1]));
    assert.notEqual(await report(1, kept), null, 'the household keeps the draft');
  });

  await t.test('deleting the home still removes its finalized evidence', async () => {
    await db.query("update public.homes set lifecycle='deleting' where id=$1", [h1]);
    await db.query('delete from public.homes where id=$1', [h1]);
    const left = (await db.query('select count(*)::int as n from public.inspection_reports where home_id=$1', [h1])).rows[0].n;
    assert.equal(left, 0);
    assert.equal((await call(2, 'list_inspection_reports', [h2])).length, 1, 'another home is untouched');
  });
});
