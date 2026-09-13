import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startDatabase } from './db-harness.mjs';
import { FK_WITHOUT_INDEX_SQL } from './fk-indexes.audit.mjs';

/*
 * A standing guard: every foreign key, present and future, has an index whose
 * leading columns are its columns. Without one, parent deletes and cascades scan
 * the child table, which holds locks for longer as homes grow. Run
 * `node tools/fk-indexes.audit.mjs --sql` to print the statements that fix it.
 */
test('every foreign key has a supporting index', async (t) => {
  const { db, close } = await startDatabase({ users: 1 });
  t.after(close);

  const keys = await db.query(`select count(*)::int n from pg_constraint c
    join pg_namespace n on n.oid = c.connamespace
    where c.contype = 'f' and n.nspname in ('public', 'private')`);
  // Positive control: an empty result must mean "all indexed", not "no keys".
  assert.ok(keys.rows[0].n > 50, `expected the full schema, saw ${keys.rows[0].n} foreign keys`);

  const { rows } = await db.query(FK_WITHOUT_INDEX_SQL);
  const missing = rows.map((r) => `${r.child}(${r.columns.join(',')})`);
  assert.deepEqual(missing, [], `foreign keys without an index: ${missing.join(', ')}`);
});
