// Prints the server API as it really is after every migration: each public
// function with its arguments, result and who may call it, every table with its
// row-security state, and every coded error the SQL raises. The blueprint's API
// section is checked against this output (docs/BLUEPRINT.md, "التحقق").
//
//   node tools/api-catalogue.mjs            JSON on stdout
import { startDatabase } from './db-harness.mjs';

const { db, close } = await startDatabase({ users: 1 });
try {
  const { rows: functions } = await db.query(`
    select p.proname as name,
           pg_get_function_identity_arguments(p.oid) as args,
           pg_get_function_result(p.oid) as returns,
           has_function_privilege('authenticated', p.oid, 'execute') as app,
           has_function_privilege('service_role', p.oid, 'execute') as service
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
    order by p.proname`);
  const { rows: tables } = await db.query(`
    select n.nspname as schema, c.relname as name, c.relrowsecurity as rls,
      (select count(*) from pg_policies pol where pol.schemaname = n.nspname and pol.tablename = c.relname)::int as policies
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r' and n.nspname in ('public', 'private') order by 1, 2`);
  const { rows: errors } = await db.query(`
    select distinct m[1] as code, m[2] as message
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
    lateral regexp_matches(p.prosrc,
      'errcode\\s*:?=\\s*''([0-9A-Z]{5})''\\s*,\\s*message\\s*:?=\\s*''([a-z_]+)''', 'gi') m
    where n.nspname in ('public', 'private') order by 1, 2`);
  console.log(JSON.stringify({ functions, tables, errors }, null, 1));
} finally {
  await close();
}
