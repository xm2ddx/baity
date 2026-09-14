import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('due_home_deletions lists only deleting homes whose files are gone', async (t) => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  const value = async (user, fn, args = [], role = 'authenticated') =>
    (await as(user, `select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(',')}) v`, args, role))[0].v;
  const svc = (fn, args = []) => value(1, fn, args, 'service_role');

  async function deleteHome(owner, name, key) {
    const home = await value(owner, 'create_home', [name, 'owner', key]);
    return home;
  }
  async function fence(owner, home) {
    const challenge = await value(owner, 'begin_home_reauth', [home, 'delete_home']);
    await svc('attest_home_reauth', [uid(owner), uid(100 + owner), challenge]);
    return value(owner, 'delete_home', [home, challenge, 1]);
  }

  const empty = await deleteHome(3, 'بيت فارغ', uid(8101));
  const withFile = await deleteHome(4, 'بيت فيه ملف', uid(8102));
  const active = await deleteHome(5, 'بيت نشط', uid(8103));
  await db.query(
    "insert into public.documents(home_id,title,kind,byte_size,created_by) values($1,'فاتورة','invoice',10,$2)",
    [withFile, uid(4)],
  );
  const emptyJob = await fence(3, empty);
  const fileJob = await fence(4, withFile);

  await t.test('the empty home is due; the one with a file and the active one are not', async () => {
    const due = await svc('due_home_deletions', [50]);
    assert.deepEqual(due.map((d) => d.home), [empty]);
    assert.equal(due[0].job, emptyJob);
    assert.ok(!due.some((d) => d.home === active));
  });

  await t.test('finishing removes it, and a home becomes due once its files are purged', async () => {
    await svc('finish_empty_home_deletion', [emptyJob]);
    assert.equal((await db.query('select 1 from public.homes where id=$1', [empty])).rows.length, 0);
    assert.deepEqual(await svc('due_home_deletions', [50]), []);

    await db.query('delete from public.documents where home_id=$1', [withFile]);
    const due = await svc('due_home_deletions', [50]);
    assert.deepEqual(due.map((d) => d.job), [fileJob]);
  });

  await t.test('only the server may call it, with a sane limit', async () => {
    await assert.rejects(value(3, 'due_home_deletions', [10]), (e) => e.code === '42501');
    await assert.rejects(svc('due_home_deletions', [0]), (e) => e.code === '22023');
  });
});
