import fs from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

// Auth is a schema fixture here, not GoTrue. The RLS/SQL execution is real PostgreSQL.
const bootstrap = `
create role anon;
create role authenticated;
create role service_role bypassrls;
create schema auth;
-- Storage schema fixture proves policies, not the external Storage service.
create schema storage;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text references storage.buckets(id),name text);
alter table storage.objects enable row level security;
grant usage on schema storage to anon,authenticated,service_role;
grant select,insert,update,delete on storage.objects to anon,authenticated;
-- Deliberately broad permissive fixture: the restrictive policy must still deny.
create policy fixture_broad_storage on storage.objects for all to anon,authenticated using(true) with check(true);
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz);
create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,created_at timestamptz default now());
create function auth.jwt() returns jsonb language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb$$;
create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
grant usage on schema public,auth to authenticated,anon,service_role;
grant execute on function auth.jwt(),auth.uid() to authenticated,anon,service_role;`;

export const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

/**
 * Boots a database with every migration applied from empty, plus `users` signed-in
 * fixtures. Returns helpers that run statements as a given user and role, so a test
 * asserts what a real client would be allowed to do rather than what the schema says.
 */
export async function startDatabase({ users = 7, log = false } = {}) {
  const db = await PGlite.create();
  await db.exec(bootstrap);
  for (const name of fs.readdirSync('supabase/migrations').sort()) {
    await db.exec(fs.readFileSync(`supabase/migrations/${name}`, 'utf8'));
  }
  if (log) {
    console.log(`Database test engine: ${(await db.query('select version()')).rows[0].version}`);
  }
  for (let i = 1; i <= users; i++) {
    await db.query('insert into auth.users values($1,$2,now())', [uid(i), `user${i}@example.test`]);
    await db.query('insert into auth.sessions(id,user_id) values($1,$2)', [uid(100 + i), uid(i)]);
  }

  const as = (user, sql, args = [], role = 'authenticated') =>
    db.transaction(async (tx) => {
      await tx.exec(`set local role ${role}`);
      await tx.query("select set_config('request.jwt.claims',$1,true)", [
        JSON.stringify({ sub: uid(user), session_id: uid(100 + user), role }),
      ]);
      return (await tx.query(sql, args)).rows;
    });

  return { db, as, close: () => db.close() };
}
