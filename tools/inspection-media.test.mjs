import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('phase 7b inspection photos are scanned evidence that stays fixed once finalized', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 9800;
  const key = () => uid(sequence++);
  const hash = 'c'.repeat(64);
  const rpc = async (user, name, args = [], service = false) =>
    as(user, `select public.${name}(${args.map((_, i) => `$${i + 1}`).join(',')}) as v`, args,
      service ? 'service_role' : 'authenticated');
  const call = async (...args) => (await rpc(...args))[0].v;
  const deny = (promise, code = '42501') => assert.rejects(promise, error => error.code === code);
  // Several refusals share SQLSTATE 22023; where the reason matters, the test
  // checks the reason, so a refusal for the wrong cause cannot pass.
  const refuse = (promise, message) =>
    assert.rejects(promise, error => error.code === '22023' && error.message === message);

  // uid(1) owner, uid(3) admin, uid(4) member of h1; uid(2) owns h2.
  const h1 = await call(1, 'create_home', ['منزل أول', 'owner', key()]);
  const h2 = await call(2, 'create_home', ['منزل ثان', 'owner', key()]);
  await db.query(
    "insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER')",
    [h1, uid(3), uid(4)],
  );
  await db.exec("update public.feature_flags set enabled=true where key='private_document_upload'");
  await db.query("insert into public.rooms(home_id,name,sort_order) values($1,'الصالة',10),($1,'المطبخ',20)", [h1]);
  await db.query("insert into public.rooms(home_id,name,sort_order) values($1,'غرفة',10)", [h2]);

  // The real path a photo takes: reserved, received and hashed by the gateway.
  const received = async (user, home) => {
    const intent = await call(user, 'request_document_upload',
      [home, 'صورة معاينة', 'inspection_report', 4, 'application/pdf', 'document-upload-v1', key()]);
    const context = await call(user, 'begin_document_ingress', [uid(user), uid(100 + user), intent], true);
    await rpc(user, 'finish_document_ingress', [uid(user), uid(100 + user), intent, 4, hash], true);
    return context.document;
  };
  // The worker takes jobs in no promised order, so scan until the named
  // document is done; any other waiting document is cleared on the way.
  const scan = async (document, verdict = 'clean') => {
    for (let attempt = 0; attempt < 20; attempt++) {
      const job = await call(1, 'lease_document_job', ['scan_document'], true);
      assert.ok(job, `no scan job left before ${document} was scanned`);
      const outcome = job.document === document ? verdict : 'clean';
      await rpc(1, 'complete_document_scan',
        [job.job, job.lease, outcome, 'application/pdf', hash, 4, 1, null, null], true);
      if (job.document === document) return;
    }
    assert.fail(`document ${document} was never scanned`);
  };
  const report = (user, id, home = h1) => call(user, 'get_inspection_report', [home, id]);
  const docState = async id =>
    (await db.query('select state from public.documents where id=$1', [id])).rows[0]?.state;

  const draft = await call(1, 'start_inspection', [h1, 'move_in', null, key()]);
  const [living, kitchen] = (await report(1, draft)).items;

  let firstPhoto, photoDoc;
  await t.test('a received photo attaches to an item, and a retry returns the same row', async () => {
    photoDoc = await received(1, h1);
    const clientId = key();
    firstPhoto = await call(1, 'attach_inspection_media', [h1, draft, living.id, photoDoc, clientId]);
    assert.equal(await call(1, 'attach_inspection_media', [h1, draft, living.id, photoDoc, clientId]), firstPhoto);
    await refuse(call(1, 'attach_inspection_media', [h1, draft, kitchen.id, photoDoc, clientId]), 'idempotency_conflict');
    await refuse(call(1, 'attach_inspection_media', [h1, draft, living.id, photoDoc, key()]), 'media_exists');

    const stored = (await db.query(
      "select encode(verified_sha256,'hex') as h from public.inspection_media where id=$1", [firstPhoto])).rows[0];
    assert.equal(stored.h, hash, 'the hash is the one the gateway computed, copied by the server');
    const current = await report(1, draft);
    const item = current.items.find(i => i.id === living.id);
    assert.equal(item.media.length, 1);
    assert.equal(item.media[0].state, 'quarantined');
    assert.equal(item.media[0].readable, true);
    assert.equal(current.expected_media_count, 1);
  });

  await t.test('only content the gateway received can be evidence, and never another home\'s', async () => {
    const reserved = (await db.query(
      "insert into public.documents(home_id,title,kind,byte_size,created_by) values($1,'لم يُرفع','other',4,$2) returning id",
      [h1, uid(1)])).rows[0].id;
    await refuse(call(1, 'attach_inspection_media', [h1, draft, living.id, reserved, key()]), 'media_not_usable');

    const foreign = await received(2, h2);
    await deny(call(1, 'attach_inspection_media', [h1, draft, living.id, foreign, key()]));
    const theirs = await call(2, 'start_inspection', [h2, 'periodic', null, key()]);
    const theirItem = (await report(2, theirs, h2)).items[0];
    await deny(call(1, 'attach_inspection_media', [h1, draft, theirItem.id, photoDoc, key()]));
    await deny(call(4, 'attach_inspection_media', [h1, draft, living.id, photoDoc, key()]),
      '42501', 'a member cannot add to the owner\'s report');
    await deny(as(1, 'select * from public.inspection_media'));
  });

  await t.test('a report waits for every photo to be scanned before it can close', async () => {
    let revision = (await report(1, draft)).revision;
    await refuse(call(1, 'finalize_inspection', [h1, draft, revision]), 'media_pending');
    await scan(photoDoc);
    assert.equal(await docState(photoDoc), 'ready');

    const rejectedDoc = await received(1, h1);
    await call(1, 'attach_inspection_media', [h1, draft, kitchen.id, rejectedDoc, key()]);
    await scan(rejectedDoc, 'rejected');
    await refuse(call(1, 'finalize_inspection', [h1, draft, revision]), 'media_rejected');
    const rejectedMedia = (await report(1, draft)).items.find(i => i.id === kitchen.id).media[0];
    assert.equal(rejectedMedia.state, 'rejected', 'the rejection is shown, not hidden');

    await call(1, 'remove_inspection_media', [h1, draft, rejectedMedia.id]);
    assert.equal((await report(1, draft)).expected_media_count, 1);
    assert.equal(await docState(rejectedDoc), 'rejected', 'removing the photo does not delete the document');
    revision = (await report(1, draft)).revision;
    assert.ok(await call(1, 'finalize_inspection', [h1, draft, revision]));
    assert.equal((await report(1, draft)).state, 'finalized');
  });

  await t.test('a finalized report keeps its photos, and their documents cannot be deleted', async () => {
    await refuse(call(1, 'remove_inspection_media', [h1, draft, firstPhoto]), 'inspection_finalized');
    await refuse(db.query('delete from public.inspection_media where id=$1', [firstPhoto]), 'inspection_finalized');
    await refuse(db.query("update public.inspection_media set verified_sha256=decode(repeat('d',64),'hex') where id=$1",
      [firstPhoto]), 'inspection_finalized');
    const other = await received(1, h1);
    await scan(other);
    await refuse(db.query(
      "insert into public.inspection_media(home_id,report_id,item_id,document_id,client_media_id,verified_sha256) values($1,$2,$3,$4,$5,decode(repeat('c',64),'hex'))",
      [h1, draft, kitchen.id, other, key()]), 'inspection_finalized');

    const revision = (await db.query('select revision from public.documents where id=$1', [photoDoc])).rows[0].revision;
    await refuse(call(1, 'delete_document', [h1, photoDoc, revision]), 'document_in_inspection');
    assert.equal(await docState(photoDoc), 'ready');
  });

  await t.test('a document whose content changed is refused as evidence', async () => {
    const tampered = await call(1, 'start_inspection', [h1, 'periodic', null, key()]);
    const item = (await report(1, tampered)).items[0];
    const doc = await received(1, h1);
    await scan(doc);
    await call(1, 'attach_inspection_media', [h1, tampered, item.id, doc, key()]);
    const revision = (await report(1, tampered)).revision;
    // Positive control: before the change this report would close.
    await db.query("update public.documents set sha256=decode(repeat('e',64),'hex') where id=$1", [doc]);
    await refuse(call(1, 'finalize_inspection', [h1, tampered, revision]), 'media_rejected');
    await db.query("update public.documents set sha256=decode($2,'hex') where id=$1", [doc, hash]);
    assert.ok(await call(1, 'finalize_inspection', [h1, tampered, revision]));
  });

  await t.test('a correction carries the photos with the time they were first received', async () => {
    const correction = await call(3, 'start_inspection_correction', [h1, draft, key()]);
    const original = (await report(1, draft)).items.find(i => i.room_name === 'الصالة').media[0];
    const copied = (await report(3, correction)).items.find(i => i.room_name === 'الصالة').media;
    assert.equal(copied.length, 1);
    assert.equal(copied[0].document_id, original.document_id);
    assert.equal(copied[0].server_received_at, original.server_received_at);
    assert.notEqual(copied[0].id, original.id);
    assert.equal((await report(3, correction)).expected_media_count, 1);
  });

  await t.test('a photo attached by someone else is shown without its title', async () => {
    const memberReport = await call(4, 'start_inspection', [h1, 'periodic', null, key()]);
    const item = (await report(4, memberReport)).items[0];
    const ownerDoc = await received(1, h1);
    await call(1, 'attach_inspection_media', [h1, memberReport, item.id, ownerDoc, key()]);
    const seen = (await report(4, memberReport)).items[0].media[0];
    assert.equal(seen.readable, false);
    assert.equal(seen.title, null);
    const owner = (await report(1, memberReport)).items[0].media[0];
    assert.equal(owner.title, 'صورة معاينة');
  });

  await t.test('deleting the home still removes finalized photos with their documents', async () => {
    await db.query("update public.homes set lifecycle='deleting' where id=$1", [h1]);
    await db.query('delete from public.documents where home_id=$1', [h1]);
    await db.query('delete from public.homes where id=$1', [h1]);
    const left = (await db.query('select count(*)::int as n from public.inspection_media where home_id=$1', [h1])).rows[0].n;
    assert.equal(left, 0);
    assert.equal((await call(2, 'list_inspection_reports', [h2])).length, 1, 'another home is untouched');
  });
});
