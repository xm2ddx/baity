import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('client error reports: codes only, bounded, anonymous in summary, 30-day retention', async (t) => {
  const {db, as, close} = await startDatabase();
  t.after(close);
  const report = (user, reports, role = 'authenticated') =>
    as(user, 'select public.report_client_errors($1::jsonb) v', [JSON.stringify(reports)], role).then((r) => r[0].v);
  const svc = async (fn, args = []) =>
    (await as(1, `select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(',')}) v`, args, 'service_role'))[0].v;
  const refused = (promise, code) => assert.rejects(promise, (e) => e.code === code);
  const good = {event_code: 'uncaught_error', error_type: 'StateError', error_code: null, app_version: '0.4.0+4', platform: 'android', occurrences: 3};

  await t.test('a well-formed batch is stored', async () => {
    assert.equal(await report(1, [good, {...good, event_code: 'flutter_error', error_type: '_TypeError'}]), 2);
    assert.equal(await report(2, [{...good, platform: 'ios', occurrences: 1}]), 1);
  });

  await t.test('free text, unknown keys and wrong shapes are refused', async () => {
    await refused(report(1, [{...good, error_type: 'Bad state: user typed ahmed@example.com'}]), '23514');
    await refused(report(1, [{...good, error_code: 'phone0551234567'}]), '23514');
    await refused(report(1, [{...good, message: 'boom'}]), '22023');
    await refused(report(1, [{...good, occurrences: '3'}]), '22023');
    await refused(report(1, [{...good, platform: 'web'}]), '23514');
    await refused(report(1, []), '22023');
    await refused(report(1, Array.from({length: 21}, () => good)), '22023');
  });

  await t.test('only a signed-in person reports, and nobody reads the table directly', async () => {
    await refused(report(1, [good], 'anon'), '42501');
    await refused(as(1, 'select * from private.client_error_reports'), '42501');
    await refused(as(1, 'select public.client_error_summary(7)'), '42501');
  });

  await t.test('a person is limited to 60 reports an hour', async () => {
    for (let i = 0; i < 3; i++) await report(3, Array.from({length: 20}, () => good));
    await refused(report(3, [good]), '22023');
  });

  await t.test('the summary counts codes and people, never who', async () => {
    const summary = await svc('client_error_summary', [7]);
    const uncaught = summary.find((s) => s.event_code === 'uncaught_error' && s.platform === 'android');
    assert.equal(uncaught.people, 2);
    assert.ok(uncaught.occurrences >= 3);
    for (const row of summary) assert.deepEqual(Object.keys(row).sort(),
      ['app_version', 'error_code', 'error_type', 'event_code', 'occurrences', 'people', 'platform']);
  });

  await t.test('reports older than 30 days are purged, and a deleted account takes its reports', async () => {
    await db.query("update private.client_error_reports set received_at = now() - interval '31 days' where user_id = $1", [uid(2)]);
    assert.equal(await svc('purge_client_error_reports'), 1);
    const before = (await db.query('select count(*)::int n from private.client_error_reports where user_id=$1', [uid(1)])).rows[0].n;
    assert.ok(before > 0);
    await db.query('delete from auth.users where id=$1', [uid(1)]);
    const after = (await db.query('select count(*)::int n from private.client_error_reports where user_id=$1', [uid(1)])).rows[0].n;
    assert.equal(after, 0);
  });
});
