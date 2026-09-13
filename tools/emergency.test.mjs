import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('phase 6f emergency information is private, typed and safe to retry', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 9000;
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
  const read = user => call(user, 'get_home_emergency', [h1]);
  const saveInfo = (user, fields, revision) => call(user, 'save_emergency_information', [
    h1, fields.breaker ?? null, fields.water ?? null, fields.extinguishers ?? [],
    fields.smoke ?? [], fields.instructions ?? null, fields.document ?? null, revision,
  ]);
  const document = async (home, creator) => (await db.query(
    "insert into public.documents(home_id,title,kind,byte_size,created_by) values($1,'وثيقة التأمين','insurance',1000,$2) returning id",
    [home, creator])).rows[0].id;

  await t.test('an empty home reads as nothing recorded, not as an error', async () => {
    const empty = await read(1);
    assert.equal(empty.information, null);
    assert.deepEqual(empty.contacts, []);
    assert.equal(empty.can_manage_contacts, true);
  });

  await t.test('the owner records locations as trimmed descriptions', async () => {
    const revision = await saveInfo(1, {
      breaker: '  خلف باب المطبخ  ', water: 'تحت مغسلة الحمام',
      extinguishers: [' المطبخ ', '', 'الممر'], smoke: ['غرفة النوم'],
      instructions: 'افصل الكهرباء قبل أي شيء آخر',
    }, 0);
    assert.equal(Number(revision), 1);
    const {information} = await read(1);
    assert.equal(information.main_breaker_location, 'خلف باب المطبخ');
    assert.deepEqual(information.extinguisher_locations, ['المطبخ', 'الممر'],
      'blank entries are formatting and order is kept');
    assert.equal(information.revision, 1);
  });

  await t.test('there is nowhere to store coordinates', async () => {
    const columns = (await db.query(
      "select column_name from information_schema.columns where table_schema='public' and table_name in ('emergency_information','emergency_contacts')",
    )).rows.map(row => row.column_name);
    assert.ok(columns.length > 10, 'positive control: the columns were read');
    assert.equal(columns.some(name => /lat|lng|lon|geo|coord|point/.test(name)), false);
  });

  await t.test('invalid lists and lengths are refused, not trimmed into shape', async () => {
    await deny(saveInfo(1, {extinguishers: ['المطبخ', 'المطبخ']}, 1), '22023');
    await deny(saveInfo(1, {extinguishers: Array.from({length: 11}, (_, i) => `موقع ${i}`)}, 1), '22023');
    await deny(saveInfo(1, {breaker: 'أ'.repeat(301)}, 1), '22023');
    await deny(saveInfo(1, {smoke: ['ب'.repeat(121)]}, 1), '22023');
    assert.equal((await read(1)).information.revision, 1, 'refusals changed nothing');
  });

  await t.test('a member updates with the current revision; a stale one conflicts', async () => {
    const next = await saveInfo(4, {breaker: 'خلف باب المطبخ', water: 'بجانب خزان الماء'}, 1);
    assert.equal(Number(next), 2);
    await deny(saveInfo(3, {water: 'مكان آخر'}, 1), '40001');
    assert.equal((await read(1)).information.water_shutoff_location, 'بجانب خزان الماء');
  });

  await t.test('retrying a save that already landed reports success, not a conflict', async () => {
    const fields = {breaker: 'خلف باب المطبخ', water: 'بجانب خزان الماء', instructions: 'اتصل بالدفاع المدني'};
    assert.equal(Number(await saveInfo(4, fields, 2)), 3);
    assert.equal(Number(await saveInfo(4, fields, 2)), 3, 'same caller, same content, previous revision');
    // The same stale revision with different content is a real conflict.
    await deny(saveInfo(4, {...fields, instructions: 'نص مختلف'}, 2), '40001');
    // And another person's identical stale write is not treated as theirs.
    await deny(saveInfo(3, fields, 2), '40001');
  });

  await t.test('viewers, strangers and revoked members see and change nothing', async () => {
    assert.equal(await read(5), null);
    assert.equal(await read(6), null);
    assert.equal(await call(2, 'get_home_emergency', [h1]), null);
    await deny(saveInfo(5, {breaker: 'x'}, 3));
    await deny(saveInfo(6, {breaker: 'x'}, 3));
    await deny(as(1, 'select * from public.emergency_information'));
    await deny(as(1, 'select * from public.emergency_contacts'));
    await deny(as(1, "insert into public.emergency_contacts(home_id,name,phone,kind) values($1,'x','999','other')", [h1]));
  });

  await t.test('the insurance document must be from this home and readable by the caller', async () => {
    const foreign = await document(h2, uid(2));
    await deny(saveInfo(1, {breaker: 'خلف باب المطبخ', document: foreign}, 3));
    const ownerDoc = await document(h1, uid(1));
    assert.equal(Number(await saveInfo(1, {
      breaker: 'خلف باب المطبخ', water: 'بجانب خزان الماء',
      instructions: 'اتصل بالدفاع المدني', document: ownerDoc,
    }, 3)), 4);
    assert.equal((await read(1)).information.insurance_document_id, ownerDoc);

    // The member may not open the owner's document: told it is restricted, not absent.
    const seen = (await read(4)).information;
    assert.equal(seen.insurance_document_id, null);
    assert.equal(seen.insurance_document_restricted, true);

    // Saving the form they can see must not silently drop the owner's link.
    assert.equal(Number(await saveInfo(4, {
      breaker: 'خلف باب المطبخ', water: 'تحت الدرج', instructions: 'اتصل بالدفاع المدني',
    }, 4)), 5);
    const stored = (await db.query('select insurance_document_id from public.emergency_information where home_id=$1', [h1])).rows[0];
    assert.equal(stored.insurance_document_id, ownerDoc);

    // Purging the document clears only the link.
    await db.query('delete from public.documents where id=$1', [ownerDoc]);
    const after = (await read(1)).information;
    assert.equal(after.insurance_document_id, null);
    assert.equal(after.insurance_document_restricted, false);
    assert.equal(after.water_shutoff_location, 'تحت الدرج');
  });

  let contact;
  await t.test('phone numbers keep what was meant and refuse what cannot be dialled', async () => {
    contact = await call(1, 'save_emergency_contact', [h1, null, ' الدفاع المدني ', '٩٩٨', 'emergency_service', 0, null, key()]);
    await call(3, 'save_emergency_contact', [h1, null, 'أبو خالد', '+966 55-123 4567', 'neighbor', 2, null, key()]);
    const contacts = (await read(1)).contacts;
    assert.deepEqual(contacts.map(c => [c.name, c.phone]),
      [['الدفاع المدني', '998'], ['أبو خالد', '+966551234567']]);
    for (const phone of ['abc', '12', '++966551234567', '0555+1234', '1234567890123456', '']) {
      await deny(call(1, 'save_emergency_contact', [h1, null, 'رقم', phone, 'other', 1, null, key()]), '22023');
    }
    await deny(call(1, 'save_emergency_contact', [h1, null, 'رقم', '999', 'plumber_friend', 1, null, key()]), '22023');
  });

  await t.test('a member edits a contact but cannot add or delete one', async () => {
    await deny(call(4, 'save_emergency_contact', [h1, null, 'جار', '0551112222', 'neighbor', 1, null, key()]));
    const edited = await call(4, 'save_emergency_contact', [h1, contact, 'الدفاع المدني', '998', 'emergency_service', 1, 1, null]);
    assert.equal(edited, contact);
    await deny(call(4, 'delete_emergency_contact', [h1, contact, 2]));
    await deny(call(4, 'save_emergency_contact', [h1, contact, 'الدفاع المدني', '998', 'emergency_service', 1, 1, null]), '40001');
    assert.equal((await read(4)).can_manage_contacts, false);
  });

  await t.test('adding a contact is replay-safe and bounded', async () => {
    const replayKey = key();
    const first = await call(1, 'save_emergency_contact', [h1, null, 'المالك', '0501234567', 'landlord', 3, null, replayKey]);
    assert.equal(await call(1, 'save_emergency_contact', [h1, null, 'المالك', '0501234567', 'landlord', 3, null, replayKey]), first);
    await deny(call(1, 'save_emergency_contact', [h1, null, 'شخص آخر', '0501234567', 'landlord', 3, null, replayKey]), '22023');
    const existing = (await read(1)).contacts.length;
    for (let i = existing; i < 20; i++) {
      await call(1, 'save_emergency_contact', [h1, null, `جهة ${i}`, `05000000${String(i).padStart(2, '0')}`, 'other', 50, null, key()]);
    }
    await deny(call(1, 'save_emergency_contact', [h1, null, 'زائدة', '0509999999', 'other', 50, null, key()]), '22023');
    assert.equal((await read(1)).contacts.length, 20);
  });

  await t.test('contacts never cross homes, and deletion checks the revision', async () => {
    const theirs = await call(2, 'save_emergency_contact', [h2, null, 'جار', '0552223333', 'neighbor', 0, null, key()]);
    await deny(call(1, 'save_emergency_contact', [h1, theirs, 'مسروق', '0552223333', 'neighbor', 0, 1, null]));
    await deny(call(1, 'delete_emergency_contact', [h1, theirs, 1]));
    await deny(call(3, 'delete_emergency_contact', [h1, contact, 1]), '40001');
    await call(3, 'delete_emergency_contact', [h1, contact, 2]);
    assert.equal((await read(1)).contacts.some(c => c.id === contact), false);
    assert.equal((await call(2, 'get_home_emergency', [h2])).contacts.length, 1);
  });

  await t.test('removing a membership takes the emergency record away with it', async () => {
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2', [h1, uid(4)]);
    assert.equal(await read(4), null);
    const revision = (await read(1)).information.revision;
    await deny(saveInfo(4, {breaker: 'x'}, revision));
  });
});
