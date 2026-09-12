import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('documents linked to an asset are listed without widening who may read them', async t => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  let sequence = 5000;
  const key = () => uid(sequence++);
  const hash = 'b'.repeat(64);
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
  await db.exec("update public.feature_flags set enabled=true where key='private_document_upload'");
  const a1 = await value(1, 'create_asset', [h1, null, 'tv', 'تلفاز', key()]);
  const a2 = await value(2, 'create_asset', [h2, null, 'tv', 'تلفاز', key()]);

  // Drives one document from reservation to ready, the way the gateway and the
  // scanner worker do, so the listing is tested against real states.
  const ready = async (user, home) => {
    const intent = await value(user, 'request_document_upload',
      [home, 'فاتورة', 'invoice', 4, 'application/pdf', 'document-upload-v1', key()]);
    const context = await value(user, 'begin_document_ingress', [uid(user), uid(100 + user), intent], true);
    await rpc(user, 'finish_document_ingress', [uid(user), uid(100 + user), intent, 4, hash], true);
    const job = await value(1, 'lease_document_job', ['scan_document'], true);
    await rpc(1, 'complete_document_scan',
      [job.job, job.lease, 'clean', 'application/pdf', hash, 4, 1, null, null], true);
    return context.document;
  };
  const listed = async (user, home, asset) =>
    (await as(user, 'select * from public.list_asset_documents($1,$2)', [home, asset])).map(row => row.id);

  const ownerDocument = await ready(1, h1);
  const memberDocument = await ready(4, h1);
  const foreignDocument = await ready(2, h2);

  await t.test('an unlinked asset lists nothing', async () => {
    assert.deepEqual(await listed(1, h1, a1), []);
  });

  await t.test('a link becomes visible to the roles that may read the document', async () => {
    await rpc(1, 'link_document', [h1, ownerDocument, a1, null, true]);
    assert.deepEqual(await listed(1, h1, a1), [ownerDocument]);
    assert.deepEqual(await listed(3, h1, a1), [ownerDocument], 'an admin may read home documents');
  });

  await t.test('linking an owner document to a shared asset does not expose it', async () => {
    assert.deepEqual(await listed(4, h1, a1), [], 'a member sees neither the row nor its title');
    await rpc(1, 'grant_document_scope', [h1, uid(4), ownerDocument, true]);
    assert.deepEqual(await listed(4, h1, a1), [ownerDocument], 'an explicit scope, not the link, grants it');
    await rpc(1, 'grant_document_scope', [h1, uid(4), ownerDocument, false]);
    assert.deepEqual(await listed(4, h1, a1), [], 'revoking the scope hides it again');
  });

  await t.test('a member still sees a document they uploaded themselves', async () => {
    await rpc(4, 'link_document', [h1, memberDocument, a1, null, true]);
    assert.deepEqual(await listed(4, h1, a1), [memberDocument]);
    assert.deepEqual((await listed(1, h1, a1)).sort(), [ownerDocument, memberDocument].sort());
  });

  await t.test('a viewer and an outsider read nothing, without learning the asset exists', async () => {
    assert.deepEqual(await listed(5, h1, a1), []);
    assert.deepEqual(await listed(2, h1, a1), []);
    assert.deepEqual(await listed(1, h2, a2), [], 'a cross-home read returns empty, not another home rows');
  });

  await t.test('a foreign document cannot be linked into this home', async () => {
    await deny(rpc(1, 'link_document', [h1, foreignDocument, a1, null, true]));
    assert.equal((await listed(1, h1, a1)).includes(foreignDocument), false);
  });

  await t.test('unlinking is restricted and removes the row from the listing', async () => {
    await deny(rpc(4, 'link_document', [h1, ownerDocument, a1, null, false]));
    await rpc(1, 'link_document', [h1, ownerDocument, a1, null, false]);
    assert.deepEqual(await listed(1, h1, a1), [memberDocument]);
  });

  await t.test('a revoked member loses the listing immediately', async () => {
    await rpc(1, 'revoke_home_member', [h1, uid(4)]);
    assert.deepEqual(await listed(4, h1, a1), []);
  });

  await t.test('no client may reach the link table directly', async () => {
    await deny(as(1, 'select * from public.document_links'));
    await deny(as(1, 'insert into public.document_links(home_id,document_id,asset_id) values($1,$2,$3)',
      [h1, memberDocument, a1]));
  });
});
