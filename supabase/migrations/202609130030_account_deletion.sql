-- 11e: account deletion with a 30-day grace period (owner decision, 2026-09-13).
-- Requesting needs a fresh email code. The account is locked at once (every
-- command already requires an active profile) but can be restored until the
-- due date. At the due date the server deletes homes the user owns alone; a
-- home shared with others blocks deletion until its ownership is transferred.
-- The Auth user is then deleted through the Auth admin API by the purge worker,
-- and every row that references the profile goes with it.
begin;

alter table public.profiles
  add column deletion_requested_at timestamptz,
  add column deletion_due_at timestamptz,
  add constraint profiles_deletion_schedule check (
    (status = 'deleting') = (deletion_requested_at is not null and deletion_due_at is not null)
  );

-- An account challenge belongs to no home.
alter table private.reauth_challenges alter column home_id drop not null;
do $$
declare c text;
begin
  select conname into c from pg_constraint
  where conrelid = 'private.reauth_challenges'::regclass and contype = 'c'
    and pg_get_constraintdef(oid) like '%delete_home%transfer_home%'
    and pg_get_constraintdef(oid) not like '%target_user_id%';
  if c is null then raise exception 'reauth operation check not found'; end if;
  execute format('alter table private.reauth_challenges drop constraint %I', c);
end $$;
alter table private.reauth_challenges
  add constraint reauth_challenges_operation_check
    check (operation in ('delete_home','transfer_home','delete_account')),
  add constraint reauth_challenges_account_scope
    check ((operation = 'delete_account') = (home_id is null));

-- References that would otherwise stop the Auth user from being deleted.
create function private.replace_profile_fk(p_table regclass, p_column text) returns void
language plpgsql set search_path='' as $$
declare c text;
begin
  select con.conname into c from pg_constraint con
    join pg_attribute a on a.attrelid = con.conrelid and a.attnum = con.conkey[1]
  where con.conrelid = p_table and con.contype = 'f' and a.attname = p_column
    and array_length(con.conkey, 1) = 1;
  if c is null then raise exception 'foreign key not found on %.%', p_table, p_column; end if;
  execute format('alter table %s drop constraint %I', p_table, c);
  execute format(
    'alter table %s add constraint %I foreign key (%I) references public.profiles(id) on delete cascade',
    p_table, c, p_column);
end $$;
select private.replace_profile_fk('private.home_invitations', 'invited_by');
select private.replace_profile_fk('private.reauth_challenges', 'target_user_id');
select private.replace_profile_fk('private.upload_intents', 'actor_id');
drop function private.replace_profile_fk(regclass, text);

-- The caller's own live session, whatever the profile status: the only way a
-- scheduled account can still read its status and cancel.
create function private.session_actor() returns uuid
language sql stable security definer set search_path='' as $$
  select p.id from public.profiles p
  join auth.sessions s on s.user_id = p.id
  where p.id = auth.uid()
    and s.id = nullif(auth.jwt()->>'session_id', '')::uuid
    and not exists(select 1 from private.revoked_sessions r where r.session_id = s.id)
$$;

create function public.my_account() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid := private.session_actor(); p public.profiles;
begin
  if actor is null then raise exception using errcode='42501', message='unauthenticated'; end if;
  select * into p from public.profiles where id = actor;
  return jsonb_build_object('status', p.status, 'deletion_due_at', p.deletion_due_at);
end $$;

create function public.account_deletion_plan() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid := private.current_actor();
begin
  if actor is null then raise exception using errcode='42501', message='unauthenticated'; end if;
  return jsonb_build_object(
    'blocked_homes', coalesce((
      select jsonb_agg(jsonb_build_object('id', h.id, 'name', h.name) order by h.name, h.id)
      from public.homes h
      where h.owner_id = actor and h.lifecycle = 'active'
        and exists(select 1 from public.home_members m where m.home_id = h.id)), '[]'::jsonb),
    'deleted_homes', coalesce((
      select jsonb_agg(jsonb_build_object('id', h.id, 'name', h.name) order by h.name, h.id)
      from public.homes h
      where h.owner_id = actor and h.lifecycle = 'active'
        and not exists(select 1 from public.home_members m where m.home_id = h.id)), '[]'::jsonb));
end $$;

create function public.begin_account_reauth() returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.require_actor(); result uuid;
begin
  if (select count(*) from private.reauth_challenges
      where actor_id = actor and issued_at > now() - interval '1 hour') >= 10 then
    raise exception using errcode='22023', message='reauth_limit';
  end if;
  insert into private.reauth_challenges(actor_id, session_id, home_id, operation)
  values (actor, (auth.jwt()->>'session_id')::uuid, null, 'delete_account')
  returning id into result;
  return result;
end $$;

-- Only the Edge verifier attests; an account challenge needs no home.
create or replace function public.attest_home_reauth(p_actor uuid, p_session uuid, p_challenge uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  update private.reauth_challenges c set verified_at = now()
  where c.id = p_challenge and c.actor_id = p_actor and c.session_id = p_session
    and c.expires_at > now() and c.consumed_at is null
    and exists(select 1 from auth.sessions s where s.id = p_session and s.user_id = p_actor)
    and not exists(select 1 from private.revoked_sessions r where r.session_id = p_session)
    and exists(select 1 from public.profiles p where p.id = p_actor and p.status = 'active')
    and (
      (c.operation = 'delete_account' and c.home_id is null)
      or exists(select 1 from public.homes h
                where h.id = c.home_id and h.owner_id = p_actor and h.lifecycle = 'active')
    );
  if not found then raise exception using errcode='42501', message='invalid_challenge'; end if;
end $$;

create function public.request_account_deletion(p_challenge uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.require_actor(); due timestamptz := now() + interval '30 days';
begin
  -- The code first: nothing about the account is answered to an unverified
  -- caller. A blocker below rolls the consumption back, so the code stays usable.
  update private.reauth_challenges set consumed_at = now()
  where id = p_challenge and home_id is null and operation = 'delete_account'
    and actor_id = actor and session_id = (auth.jwt()->>'session_id')::uuid
    and expires_at > now() and verified_at is not null and consumed_at is null;
  if not found then raise exception using errcode='42501', message='reauth_required'; end if;
  if exists(select 1 from public.homes h
            where h.owner_id = actor and h.lifecycle = 'active'
              and exists(select 1 from public.home_members m where m.home_id = h.id)) then
    raise exception using errcode='22023', message='owned_homes_with_members';
  end if;
  perform private.audit('account_deletion_requested', null, null);
  update public.profiles
  set status = 'deleting', deletion_requested_at = now(), deletion_due_at = due
  where id = actor;
  return jsonb_build_object('deletion_due_at', due);
end $$;

create function public.cancel_account_deletion() returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.session_actor();
begin
  if actor is null then raise exception using errcode='42501', message='unauthenticated'; end if;
  update public.profiles
  set status = 'active', deletion_requested_at = null, deletion_due_at = null
  where id = actor and status = 'deleting' and deletion_due_at > now();
  if not found then raise exception using errcode='22023', message='not_scheduled'; end if;
  perform private.audit('account_deletion_cancelled', null, null);
end $$;

-- Purge worker: accounts past their date, oldest first.
create function public.due_account_deletions(p_limit integer) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode='22023', message='invalid_limit';
  end if;
  return coalesce((
    select jsonb_agg(d.id order by d.deletion_due_at, d.id)
    from (select id, deletion_due_at from public.profiles
          where status = 'deleting' and deletion_due_at <= now()
          order by deletion_due_at, id limit p_limit) d), '[]'::jsonb);
end $$;

-- One step of a purge. Returns what the worker should do:
--   ready             no owned homes remain; delete the Auth user now
--   waiting_for_homes owned homes are being deleted; try again later
--   blocked           an owned home gained members during the grace period
--   not_due / gone    nothing to do
create function public.prepare_account_purge(p_user uuid) returns text
language plpgsql security definer set search_path='' as $$
declare p public.profiles; h public.homes; blocked boolean := false;
begin
  select * into p from public.profiles where id = p_user for update;
  if not found then return 'gone'; end if;
  if p.status <> 'deleting' or p.deletion_due_at > now() then return 'not_due'; end if;
  perform 1 from public.homes where owner_id = p_user and lifecycle = 'active' order by id for update;
  -- Decide before touching anything: a blocked purge deletes no home at all.
  select exists(select 1 from public.homes hm
                where hm.owner_id = p_user and hm.lifecycle = 'active'
                  and exists(select 1 from public.home_members m where m.home_id = hm.id))
    into blocked;
  if blocked then return 'blocked'; end if;
  for h in select * from public.homes where owner_id = p_user and lifecycle = 'active' order by id loop
    update public.homes
    set lifecycle = 'deleting', deletion_generation = deletion_generation + 1,
        revision = revision + 1, updated_at = now()
    where id = h.id;
    update private.home_invitations set revoked_at = now() where home_id = h.id;
    delete from private.ownership_acceptances where home_id = h.id;
    insert into private.deletion_jobs(home_id, generation) values (h.id, h.deletion_generation + 1);
    insert into private.audit_events(home_id, event_code, resource_id)
    values (h.id, 'home_deletion_requested', p_user);
  end loop;
  delete from public.home_members where user_id = p_user;
  if exists(select 1 from public.homes where owner_id = p_user) then return 'waiting_for_homes'; end if;
  return 'ready';
end $$;

-- Signing out must still work for a scheduled account: it is the first thing
-- the app does after scheduling, and the pending screen offers it too.
create or replace function public.revoke_current_session() returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.session_actor();
begin
  if actor is null then raise exception using errcode='42501', message='unauthenticated'; end if;
  insert into private.revoked_sessions(session_id, user_id)
  values ((auth.jwt()->>'session_id')::uuid, actor) on conflict do nothing;
  perform private.audit('session_revoked', null, null);
end $$;

revoke all on function private.session_actor(), public.my_account(), public.account_deletion_plan(),
  public.begin_account_reauth(), public.request_account_deletion(uuid), public.cancel_account_deletion(),
  public.due_account_deletions(integer), public.prepare_account_purge(uuid)
  from public, anon, authenticated;
grant execute on function public.my_account(), public.account_deletion_plan(), public.begin_account_reauth(),
  public.request_account_deletion(uuid), public.cancel_account_deletion() to authenticated;
grant execute on function public.due_account_deletions(integer), public.prepare_account_purge(uuid) to service_role;
commit;
