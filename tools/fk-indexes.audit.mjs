import { startDatabase } from './db-harness.mjs';

/**
 * Foreign keys whose referencing columns are not the leading columns of any
 * index. Such a key makes every parent delete, cascade or set-null scan the
 * whole child table. Currency codes are exempt: a tiny static table that is
 * never deleted from.
 */
export const FK_WITHOUT_INDEX_SQL = `
  select c.conrelid::regclass::text as child,
         array(select a.attname::text from unnest(c.conkey) with ordinality k(attnum, ord)
               join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum
               order by k.ord) as columns,
         c.confrelid::regclass::text as parent
  from pg_constraint c
  join pg_namespace n on n.oid = c.connamespace
  where c.contype = 'f' and n.nspname in ('public', 'private')
    and c.confrelid <> 'public.currency_codes'::regclass
    and not exists (
      select 1 from pg_index i
      where i.indrelid = c.conrelid
        and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] = c.conkey
    )
  order by 1, 2`;

// Run directly: print the list, or with --sql the statements that close it.
if (import.meta.url === `file://${process.argv[1].replace(/\\/g, '/').replace(/^([A-Za-z]):/, '/$1:')}`) {
  const { db, close } = await startDatabase({ users: 1 });
  try {
    const { rows } = await db.query(FK_WITHOUT_INDEX_SQL);
    if (process.argv.includes('--sql')) {
      for (const row of rows) {
        const table = row.child.includes('.') ? row.child : `public.${row.child}`;
        const bare = table.split('.')[1];
        const name = `${bare}_${row.columns.join('_')}_fk_idx`.slice(0, 63);
        console.log(`create index ${name} on ${table}(${row.columns.join(', ')});`);
      }
    } else {
      for (const row of rows) console.log(`${row.child}(${row.columns.join(',')}) -> ${row.parent}`);
      console.log(`unindexed foreign keys: ${rows.length}`);
    }
  } finally {
    await close();
  }
}
