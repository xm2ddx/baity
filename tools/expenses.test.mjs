import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('phase 5c expenses keep money exact and per currency', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 8000;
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
  const asset = await value(1, 'create_asset', [h1, null, 'air_conditioner', 'مكيف', key()]);
  const foreignAsset = await value(2, 'create_asset', [h2, null, 'tv', 'تلفاز', key()]);
  const today = (await db.query('select current_date::text as d')).rows[0].d;
  const save = (user, args) => value(user, 'save_expense', args);

  await t.test('an amount is stored exactly as written, not as a float', async () => {
    const id = await save(1, [h1, asset, null, '1234.56', 'SAR', today, 'maintenance', null, null, null, key()]);
    const stored = (await db.query('select amount::text as amount from public.expenses where id=$1', [id]))
      .rows[0].amount;
    assert.equal(stored, '1234.5600');
    const listed = (await as(1, 'select * from public.list_expenses($1)', [h1]))[0];
    assert.equal(listed.amount, '1234.5600', 'the wire value is a string, never a JSON number');
    assert.equal(typeof listed.amount, 'string');
  });

  await t.test('a currency refuses more precision than it has', async () => {
    // SAR has two minor units; a third decimal is a typo or a unit mix-up.
    await deny(save(1, [h1, asset, null, '10.555', 'SAR', today, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, asset, null, '10.5', 'QQQ', today, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, asset, null, '-5.00', 'SAR', today, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, asset, null, '1e5', 'SAR', today, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, asset, null, '10,50', 'SAR', today, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, asset, null, null, 'SAR', today, 'repair', null, null, null, key()]), '22023');
  });

  await t.test('money cannot be spent tomorrow, nor in another home', async () => {
    const tomorrow = (await db.query('select (current_date+1)::text as d')).rows[0].d;
    await deny(save(1, [h1, asset, null, '10.00', 'SAR', tomorrow, 'repair', null, null, null, key()]), '22023');
    await deny(save(1, [h1, foreignAsset, null, '10.00', 'SAR', today, 'repair', null, null, null, key()]));
  });

  await t.test('a refund is its own record, never a negative amount', async () => {
    await save(1, [h1, asset, null, '200.00', 'SAR', today, 'purchase', null, null, null, key()]);
    await save(1, [h1, asset, null, '50.00', 'SAR', today, 'refund', 'إرجاع جزئي', null, null, key()]);
    const totals = await as(1, 'select * from public.expense_totals($1)', [h1]);
    const refund = totals.find(row => row.expense_kind === 'refund');
    const purchase = totals.find(row => row.expense_kind === 'purchase');
    assert.equal(refund.total, '50.0000');
    assert.equal(purchase.total, '200.0000');
    assert.equal(
      totals.some(row => Number(row.total) < 0), false,
      'nothing is hidden inside a sign',
    );
  });

  await t.test('totals never cross a currency boundary', async () => {
    await db.query("insert into public.currency_codes values ('USD',2) on conflict do nothing");
    await save(1, [h1, asset, null, '100.00', 'USD', today, 'purchase', null, null, null, key()]);
    const totals = await as(1, 'select * from public.expense_totals($1)', [h1]);
    const currencies = [...new Set(totals.map(row => row.currency_code))].sort();
    assert.deepEqual(currencies, ['SAR', 'USD']);
    const usdPurchase = totals.find(
      row => row.currency_code === 'USD' && row.expense_kind === 'purchase');
    assert.equal(usdPurchase.total, '100.0000', 'SAR and USD are never added together');
  });

  let memberExpense;
  await t.test('a member records and corrects, but never deletes history', async () => {
    memberExpense = await save(4, [h1, asset, null, '75.25', 'SAR', today, 'repair', null, null, null, key()]);
    const revision = (await db.query('select revision from public.expenses where id=$1', [memberExpense]))
      .rows[0].revision;
    await save(4, [h1, asset, null, '80.00', 'SAR', today, 'repair', 'صححت المبلغ', memberExpense, revision, key()]);
    assert.equal((await db.query('select amount::text as amount from public.expenses where id=$1',
      [memberExpense])).rows[0].amount, '80.0000');
    await deny(rpc(4, 'delete_expense', [h1, memberExpense, revision + 1]));
  });

  await t.test('an owner deletes only with the matching revision', async () => {
    const revision = (await db.query('select revision from public.expenses where id=$1', [memberExpense]))
      .rows[0].revision;
    await deny(rpc(1, 'delete_expense', [h1, memberExpense, revision + 5]), '40001');
    await rpc(1, 'delete_expense', [h1, memberExpense, revision]);
    assert.equal((await db.query('select count(*)::int as n from public.expenses where id=$1',
      [memberExpense])).rows[0].n, 0);
  });

  await t.test('a replayed save returns the first record, not a second charge', async () => {
    const reuse = key();
    const first = await save(1, [h1, asset, null, '33.00', 'SAR', today, 'other', null, null, null, reuse]);
    assert.equal(await save(1, [h1, asset, null, '33.00', 'SAR', today, 'other', null, null, null, reuse]), first);
    await deny(save(1, [h1, asset, null, '34.00', 'SAR', today, 'other', null, null, null, reuse]), '22023');
  });

  await t.test('spending can be tied to the maintenance that caused it', async () => {
    const task = await value(1, 'create_manual_task', [h1, asset, 'تغيير قطعة', today, false, key()]);
    const revision = (await db.query('select revision from public.maintenance_tasks where id=$1', [task]))
      .rows[0].revision;
    const event = await value(1, 'complete_task', [h1, task, today, null, null, revision, key()]);
    const expense = await save(1, [h1, asset, event, '450.00', 'SAR', today, 'maintenance', null, null, null, key()]);
    assert.equal((await as(1, 'select * from public.list_expenses($1,$2)', [h1, asset]))
      .find(row => row.id === expense).maintenance_event_id, event);
    // The history the money points at cannot be deleted out from under it.
    await deny(as(1, 'delete from public.maintenance_events where id=$1', [event]));
  });

  await t.test('a viewer sees no amounts at all', async () => {
    assert.deepEqual(await as(5, 'select * from public.expenses'), []);
    assert.deepEqual(await as(5, 'select * from public.list_expenses($1)', [h1]), []);
    assert.deepEqual(await as(5, 'select * from public.expense_totals($1)', [h1]), []);
    await deny(save(5, [h1, asset, null, '10.00', 'SAR', today, 'other', null, null, null, key()]));
  });

  await t.test('no client writes the ledger directly, and no home reads another', async () => {
    await deny(as(1,
      "insert into public.expenses(home_id,amount,currency_code,occurred_on,expense_kind) values($1,1,'SAR',current_date,'other')",
      [h1]));
    await deny(as(1, 'update public.expenses set amount=0 where home_id=$1', [h1]));
    assert.deepEqual(await as(2, 'select * from public.list_expenses($1)', [h1]), []);
    assert.deepEqual(await as(1, 'select * from public.expense_totals($1)', [h2]), []);
  });
});
