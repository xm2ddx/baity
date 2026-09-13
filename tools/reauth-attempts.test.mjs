import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase, uid} from './db-harness.mjs';

test('re-auth codes: at most 3 sends and 5 guesses per challenge', async (t) => {
  const {as, close} = await startDatabase();
  t.after(close);
  const call = async (user, fn, args = [], role = 'authenticated') =>
    (await as(user, `select public.${fn}(${args.map((_, i) => `$${i + 1}`).join(',')}) v`, args, role))[0].v;
  const svc = (fn, args = []) => call(1, fn, args, 'service_role');

  const home = await call(1, 'create_home', ['بيت الاختبار', 'owner', uid(7101)]);
  const challenge = await call(1, 'begin_home_reauth', [home, 'delete_home']);
  const step = (name, {actor = uid(1), session = uid(101), id = challenge} = {}) =>
    svc('note_reauth_step', [actor, session, id, name]);

  await t.test('sends stop after three and guesses after five', async () => {
    for (let i = 0; i < 3; i++) assert.equal(await step('request'), true);
    assert.equal(await step('request'), false);
    for (let i = 0; i < 5; i++) assert.equal(await step('verify'), true);
    assert.equal(await step('verify'), false);
  });

  await t.test('another user or another session never spends or gains a count', async () => {
    const fresh = await call(1, 'begin_home_reauth', [home, 'delete_home']);
    assert.equal(await step('verify', {actor: uid(2), id: fresh}), false);
    assert.equal(await step('verify', {session: uid(102), id: fresh}), false);
    assert.equal(await step('verify', {id: uid(9999)}), false);
    for (let i = 0; i < 5; i++) assert.equal(await step('verify', {id: fresh}), true);
  });

  await t.test('a verified challenge takes no more guesses', async () => {
    const next = await call(1, 'begin_home_reauth', [home, 'delete_home']);
    assert.equal(await step('verify', {id: next}), true);
    await svc('attest_home_reauth', [uid(1), uid(101), next]);
    assert.equal(await step('verify', {id: next}), false);
  });

  await t.test('only the Edge verifier may count, and only known steps', async () => {
    const other = await call(1, 'begin_home_reauth', [home, 'delete_home']);
    await assert.rejects(call(1, 'note_reauth_step', [uid(1), uid(101), other, 'verify']), (e) => e.code === '42501');
    await assert.rejects(svc('note_reauth_step', [uid(1), uid(101), other, 'guess']), (e) => e.code === '22023');
  });
});
