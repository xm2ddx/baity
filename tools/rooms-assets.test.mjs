import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startDatabase, uid } from './db-harness.mjs';

test('phase 3 rooms, assets and viewer scopes in PostgreSQL', async (t) => {
  const { db, as, close } = await startDatabase();
  t.after(close);

  let nextKey = 300;
  const key = () => uid(nextKey++);
  const denies = async (user, sql, args = [], code = '42501') => {
    await assert.rejects(as(user, sql, args), (error) => error.code === code);
  };
  const newHome = async (user, name, k) =>
    (await as(user, 'select public.create_home($1,$2,$3) as id', [name, 'owner', uid(k)]))[0].id;
  const newRoom = async (user, home, name, floor = null) =>
    (await as(user, 'select public.create_room($1,$2,$3,$4) as id', [home, name, floor, key()]))[0].id;
  const newAsset = async (user, home, room, category, name) =>
    (await as(user, 'select public.create_asset($1,$2,$3,$4,$5) as id', [home, room, category, name, key()]))[0].id;
  const readAsset = async (user, home, id) =>
    (await as(user, 'select public.get_asset($1,$2) as asset', [home, id]))[0].asset;

  // user 1 owns h1 with admin 3, member 4 and viewer 5. user 2 owns h2.
  const h1 = await newHome(1, 'فيلا الرياض', 201);
  const h2 = await newHome(2, 'شقة جدة', 202);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')",
    [h1, uid(3), uid(4), uid(5)],
  );
  const livingRoom = await newRoom(1, h1, 'الصالة', 'الدور الأرضي');
  const otherHomeRoom = await newRoom(2, h2, 'غرفة');

  await t.test('a member records rooms, a viewer cannot, and a stale revision is refused', async () => {
    const kitchen = await newRoom(4, h1, 'المطبخ', 'الدور الأرضي');
    assert.ok(kitchen);
    await denies(5, 'select public.create_room($1,$2,$3,$4)', [h1, 'ممنوع', null, key()]);
    await denies(2, 'select public.create_room($1,$2,$3,$4)', [h1, 'ممنوع', null, key()]);
    assert.equal(
      (await as(4, 'select public.update_room($1,$2,$3,$4,$5,$6) as revision', [h1, kitchen, 'المطبخ الرئيسي', null, null, 1]))[0].revision,
      2,
    );
    await denies(4, 'select public.update_room($1,$2,$3,$4,$5,$6)', [h1, kitchen, 'قديم', null, null, 1], '40001');
    // A room of another home is not found, rather than reported as forbidden.
    await denies(1, 'select public.update_room($1,$2,$3,$4,$5,$6)', [h1, otherHomeRoom, 'اختراق', null, null, 1]);
  });

  await t.test('an asset cannot be placed in another home room', async () => {
    await denies(1, 'select public.create_asset($1,$2,$3,$4,$5)', [h1, otherHomeRoom, 'tv', 'تلفاز', key()], '23503');
    const tv = await newAsset(1, h1, livingRoom, 'tv', 'تلفاز الصالة');
    await denies(1, 'select public.update_asset($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [h1, tv, null, null, null, null, null, otherHomeRoom, 1], '23503');
    assert.equal((await readAsset(1, h1, tv)).room_id, livingRoom);
  });

  await t.test('a room holding assets is not deleted silently', async () => {
    const store = await newRoom(1, h1, 'المستودع');
    const pump = await newAsset(1, h1, store, 'water_pump', 'مضخة');
    await denies(4, 'select public.delete_room($1,$2)', [h1, store]);
    await denies(1, 'select public.delete_room($1,$2)', [h1, store], '23503');
    await as(1, 'select public.update_asset($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [h1, pump, null, null, null, null, null, livingRoom, 1]);
    await as(1, 'select public.delete_room($1,$2)', [h1, store]);
    assert.equal((await as(1, 'select * from public.list_rooms($1) where id=$2', [h1, store])).length, 0);
  });

  await t.test('a viewer reads nothing raw and the projection withholds identifiers', async () => {
    const ac = await newAsset(1, h1, livingRoom, 'air_conditioner', 'مكيف LG');
    await as(1, 'select public.add_asset_identifier($1,$2,$3,$4)', [h1, ac, 'serial', 'SN-AC-001']);

    assert.deepEqual(await as(5, 'select * from public.assets'), []);
    assert.deepEqual(await as(5, 'select * from public.asset_identifiers'), []);
    assert.deepEqual(await as(5, 'select * from public.asset_metadata'), []);
    assert.deepEqual(await as(5, 'select * from public.rooms'), []);
    assert.deepEqual(await as(5, 'select * from public.list_assets($1)', [h1]), []);
    assert.equal(await readAsset(5, h1, ac), null);
    assert.deepEqual(await as(5, 'select * from public.list_shared_assets($1)', [h1]), []);

    await denies(4, 'select public.grant_asset_scope($1,$2,$3)', [h1, uid(5), ac]);
    await as(3, 'select public.grant_asset_scope($1,$2,$3)', [h1, uid(5), ac]);
    const shared = await as(5, 'select * from public.list_shared_assets($1)', [h1]);
    assert.equal(shared.length, 1);
    assert.deepEqual(Object.keys(shared[0]).sort(), ['brand', 'category_code', 'condition', 'id', 'model', 'name']);
    // Still no raw row and still no identifier, even for the asset now shared.
    assert.deepEqual(await as(5, 'select * from public.assets'), []);
    assert.equal(await readAsset(5, h1, ac), null);

    await as(1, 'select public.revoke_asset_scope($1,$2,$3)', [h1, uid(5), ac]);
    assert.deepEqual(await as(5, 'select * from public.list_shared_assets($1)', [h1]), []);
  });

  await t.test('the same serial lives in two homes, and a duplicate inside one home is a hint', async () => {
    const first = await newAsset(1, h1, livingRoom, 'refrigerator', 'ثلاجة');
    const second = await newAsset(1, h1, livingRoom, 'freezer', 'فريزر');
    const add = async (user, home, asset, value) =>
      (await as(user, 'select public.add_asset_identifier($1,$2,$3,$4) as result', [home, asset, 'serial', value]))[0].result;

    assert.equal((await add(1, h1, first, 'SN-SHARED-9')).duplicate_in_home, false);
    const duplicate = await add(4, h1, second, ' sn-shared-9 ');
    assert.equal(duplicate.duplicate_in_home, true, 'normalized comparison must catch case and spacing');
    // Another home is a separate world: no warning, no visibility, no conflict.
    const elsewhere = await newAsset(2, h2, otherHomeRoom, 'refrigerator', 'ثلاجة');
    assert.equal((await add(2, h2, elsewhere, 'SN-SHARED-9')).duplicate_in_home, false);

    // Re-adding the same value to the same asset is idempotent, not an error.
    const again = await add(1, h1, first, 'SN-SHARED-9');
    assert.equal(again.id, (await add(1, h1, first, 'sn-shared-9')).id);
    assert.equal((await readAsset(1, h1, first)).identifiers.length, 1);

    const identifier = (await readAsset(1, h1, first)).identifiers[0].id;
    await denies(5, 'select public.remove_asset_identifier($1,$2)', [h1, identifier]);
    await as(4, 'select public.remove_asset_identifier($1,$2)', [h1, identifier]);
    assert.equal((await readAsset(1, h1, first)).identifiers.length, 0);
  });

  await t.test('metadata follows the category template and never duplicates a known fact', async () => {
    const ac = await newAsset(1, h1, livingRoom, 'air_conditioner', 'مكيف الصالة');
    const set = (user, properties, revision) =>
      as(user, 'select public.set_asset_metadata($1,$2,$3,$4) as revision', [h1, ac, properties, revision]);

    assert.equal((await set(4, { capacity_btu: '18000', filter_type: 'HEPA' }, 1))[0].revision, 2);
    assert.deepEqual((await readAsset(1, h1, ac)).metadata.properties, { capacity_btu: '18000', filter_type: 'HEPA' });
    await denies(1, 'select public.set_asset_metadata($1,$2,$3,$4)', [h1, ac, { capacity_btu: '9000' }, 1], '40001');
    await denies(1, 'select public.set_asset_metadata($1,$2,$3,$4)', [h1, ac, { unknown_key: 'x' }, 2], '22023');
    // brand/model/serial have their own home; a second copy would rot.
    await denies(1, 'select public.set_asset_metadata($1,$2,$3,$4)', [h1, ac, { serial: 'SN-1' }, 2], '22023');
    const oversized = Object.fromEntries(Array.from({ length: 40 }, (_, i) => [`k${i}`, 'v']));
    await denies(1, 'select public.set_asset_metadata($1,$2,$3,$4)', [h1, ac, oversized, 2], '22023');
    assert.deepEqual((await readAsset(1, h1, ac)).metadata.properties, { capacity_btu: '18000', filter_type: 'HEPA' });
  });

  await t.test('replacement records history and refuses self or foreign assets', async () => {
    const old = await newAsset(1, h1, livingRoom, 'water_heater', 'سخان قديم');
    const fresh = await newAsset(1, h1, livingRoom, 'water_heater', 'سخان جديد');
    const foreign = await newAsset(2, h2, otherHomeRoom, 'water_heater', 'سخان آخر');

    await denies(1, 'select public.replace_asset($1,$2,$3,$4)', [h1, old, old, 1], '22023');
    await denies(1, 'select public.replace_asset($1,$2,$3,$4)', [h1, old, foreign, 1], '22023');
    await denies(4, 'select public.replace_asset($1,$2,$3,$4)', [h1, old, fresh, 1]);
    await as(3, 'select public.replace_asset($1,$2,$3,$4)', [h1, old, fresh, 1]);

    const replaced = await readAsset(1, h1, old);
    assert.equal(replaced.lifecycle, 'replaced');
    assert.equal(replaced.replaced_by_id, fresh);
    // The replacement is now history: deleting it would orphan the record.
    await denies(1, 'select public.delete_asset($1,$2)', [h1, fresh], '23503');
    await denies(4, 'select public.delete_asset($1,$2)', [h1, old]);
    await as(1, 'select public.delete_asset($1,$2)', [h1, old]);
    await as(1, 'select public.delete_asset($1,$2)', [h1, fresh]);
  });

  await t.test('a future purchase date is refused', async () => {
    const oven = await newAsset(1, h1, livingRoom, 'oven', 'فرن');
    await denies(1, 'select public.update_asset($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [h1, oven, null, null, null, '2999-01-01', null, null, 1], '22023');
    assert.equal(
      (await as(1, 'select public.update_asset($1,$2,$3,$4,$5,$6,$7,$8,$9) as revision',
        [h1, oven, null, 'LG', 'X1', '2024-03-01', 'good', null, 1]))[0].revision,
      2,
    );
    const stored = await readAsset(1, h1, oven);
    assert.equal(stored.brand, 'LG');
    assert.equal(stored.condition, 'good');
  });

  await t.test('a repeated create with the same key returns the same asset', async () => {
    const reuse = key();
    const first = (await as(1, 'select public.create_asset($1,$2,$3,$4,$5) as id', [h1, livingRoom, 'router', 'راوتر', reuse]))[0].id;
    const second = (await as(1, 'select public.create_asset($1,$2,$3,$4,$5) as id', [h1, livingRoom, 'router', 'راوتر', reuse]))[0].id;
    assert.equal(first, second);
    await denies(1, 'select public.create_asset($1,$2,$3,$4,$5)', [h1, livingRoom, 'router', 'راوتر آخر', reuse], '22023');
  });

  await t.test('an unknown category is refused, and a new one needs no schema change', async () => {
    await denies(1, 'select public.create_asset($1,$2,$3,$4,$5)', [h1, livingRoom, 'teleporter', 'جهاز', key()], '22023');
    await db.query(
      "insert into public.asset_categories(code,label_key,metadata_schema) values('heat_pump','category.heat_pump','{\"allowed_keys\":[\"power_kw\"]}')",
    );
    const pump = await newAsset(1, h1, livingRoom, 'heat_pump', 'مضخة حرارية');
    assert.equal((await readAsset(1, h1, pump)).category_code, 'heat_pump');
    assert.ok((await as(1, 'select * from public.list_asset_categories()')).some((row) => row.code === 'heat_pump'));
  });

  await t.test('feature flags are readable by a member and not writable by anyone', async () => {
    const flags = await as(4, 'select * from public.list_feature_flags()');
    assert.ok(flags.some((flag) => flag.key === 'sensitive_operation_reauth' && flag.enabled === true));
    await denies(1, "update public.feature_flags set enabled=false where key='sensitive_operation_reauth'");
    await denies(1, "insert into public.asset_categories(code,label_key) values('x_cat','x')");
  });

  await t.test('a revoked member loses room and asset access immediately', async () => {
    assert.ok((await as(4, 'select * from public.list_assets($1)', [h1])).length > 0);
    await as(1, 'select public.revoke_home_member($1,$2)', [h1, uid(4)]);
    assert.deepEqual(await as(4, 'select * from public.list_assets($1)', [h1]), []);
    assert.deepEqual(await as(4, 'select * from public.list_rooms($1)', [h1]), []);
    assert.deepEqual(await as(4, 'select * from public.assets'), []);
    await denies(4, 'select public.create_asset($1,$2,$3,$4,$5)', [h1, livingRoom, 'tv', 'تلفاز', key()]);
  });
});
