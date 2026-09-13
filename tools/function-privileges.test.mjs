import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startDatabase } from './db-harness.mjs';

/*
 * A standing guard over every migration, present and future. A function created
 * without an explicit revoke keeps PostgreSQL's default EXECUTE grant to PUBLIC;
 * reading migration text for the revoke missed exactly that once. This asks the
 * database itself, after all migrations have run.
 */
test('no function in public or private is executable by anon or PUBLIC', async (t) => {
  const { db, as, close } = await startDatabase();
  t.after(close);

  const { rows } = await db.query(`
    select p.oid::regprocedure::text as fn,
      has_function_privilege('anon', p.oid, 'execute') as anon,
      exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
              where a.grantee = 0 and a.privilege_type = 'EXECUTE') as public_exec
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')`);

  // Positive control: an empty result must mean "all revoked", not "no rows".
  assert.ok(rows.length > 50, `expected the full catalogue, saw ${rows.length} functions`);

  const exposed = rows.filter((r) => r.anon || r.public_exec).map((r) => r.fn).sort();
  assert.deepEqual(exposed, [], `executable by anon or PUBLIC: ${exposed.join(', ')}`);

  // The helper that prompted this guard is refused even to a signed-in user…
  await assert.rejects(
    as(1, `select private.assert_asset_properties('tv', '{}'::jsonb)`),
    (error) => error.code === '42501',
  );
  // …while an intended client entry point is still executable (negative tests
  // are meaningless if everything is simply denied).
  const allowed = await db.query(
    `select has_function_privilege('authenticated', 'public.list_my_homes()', 'execute') as ok`,
  );
  assert.equal(allowed.rows[0].ok, true);
});
