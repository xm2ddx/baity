-- Phase 2: no client writes; commands enforce identity, locking and field allowlists.
begin;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text check (char_length(display_name) between 1 and 80),
  locale text not null default 'ar' check (locale in ('ar','en')),
  status text not null default 'active' check (status in ('active','deleting')),
  created_at timestamptz not null default now()
);
create table public.currency_codes (
  code char(3) primary key,
  minor_units smallint not null check (minor_units between 0 and 4)
);
insert into public.currency_codes values ('SAR',2);
create table public.homes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  tenure text not null default 'owner' check (tenure in ('owner','tenant','other')),
  timezone text not null default 'Asia/Riyadh',
  currency_code char(3) not null default 'SAR' references public.currency_codes(code),
  lifecycle text not null default 'active' check (lifecycle in ('active','deleting')),
  revision bigint not null default 1 check (revision>0),
  deletion_generation bigint not null default 0 check (deletion_generation>=0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(id,owner_id)
);
create index homes_owner_idx on public.homes(owner_id);
create table public.home_members (
  home_id uuid not null references public.homes(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('ADMIN','MEMBER','VIEWER')),
  created_at timestamptz not null default now(),
  primary key(home_id,user_id)
);
create index home_members_user_idx on public.home_members(user_id,home_id);
create table private.audit_events (
  id uuid primary key default gen_random_uuid(), actor_id uuid,
  home_id uuid, event_code text not null, resource_id uuid,
  correlation_id uuid not null default gen_random_uuid(),
  occurred_at timestamptz not null default now()
);
create table private.operation_receipts (
  actor_id uuid not null references public.profiles(id) on delete cascade,
  operation text not null, key uuid not null,
  request_hash bytea not null, result_id uuid not null,
  created_at timestamptz not null default now(),
  primary key(actor_id,operation,key)
);
create table private.revoked_sessions (
  session_id uuid primary key, user_id uuid not null,
  revoked_at timestamptz not null default now()
);
create table private.home_invitations (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  invited_email text not null check (char_length(invited_email) between 3 and 254),
  token_digest bytea not null unique,
  role text not null check (role in ('ADMIN','MEMBER','VIEWER')),
  invited_by uuid not null references public.profiles(id),
  expires_at timestamptz not null default now()+interval '24 hours',
  accepted_at timestamptz, revoked_at timestamptz,
  created_at timestamptz not null default now()
);
create index invitations_home_idx on private.home_invitations(home_id);
create table private.reauth_challenges (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles(id) on delete cascade,
  session_id uuid not null, home_id uuid not null references public.homes(id) on delete cascade,
  operation text not null check(operation in ('delete_home','transfer_home')),
  target_user_id uuid references public.profiles(id),
  issued_at timestamptz not null default now(), expires_at timestamptz not null default now()+interval '5 minutes',
  verified_at timestamptz, consumed_at timestamptz,
  check ((operation='transfer_home') = (target_user_id is not null))
);
create table private.ownership_acceptances (
  home_id uuid not null references public.homes(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  owner_id uuid not null, revision bigint not null,
  expires_at timestamptz not null default now()+interval '1 hour',
  primary key(home_id,user_id)
);
create table private.deletion_jobs (
  id uuid primary key default gen_random_uuid(), home_id uuid not null unique,
  generation bigint not null, state text not null default 'pending' check(state in ('pending','complete')),
  created_at timestamptz not null default now(), completed_at timestamptz
);

create function private.current_actor() returns uuid
language sql stable security definer set search_path='' as $$
  select p.id from public.profiles p
  join auth.sessions s on s.user_id=p.id
  where p.id=auth.uid() and p.status='active'
    and s.id=nullif(auth.jwt()->>'session_id','')::uuid
    and not exists(select 1 from private.revoked_sessions r where r.session_id=s.id)
$$;
create function private.home_role(p_home uuid) returns text
language sql stable security definer set search_path='' as $$
  select case when h.owner_id=private.current_actor() then 'OWNER' else m.role end
  from public.homes h left join public.home_members m
    on m.home_id=h.id and m.user_id=private.current_actor()
  where h.id=p_home and h.lifecycle='active' and private.current_actor() is not null
$$;
create function private.require_actor() returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.current_actor();
begin
  if actor is null then raise exception using errcode='42501',message='unauthenticated'; end if;
  -- Serializes commands for an actor, including idempotency and account deletion.
  perform 1 from public.profiles where id=actor and status='active' for update;
  if not found then raise exception using errcode='42501',message='unauthenticated'; end if;
  return actor;
end $$;
create function private.lock_home(p_home uuid,p_roles text[]) returns public.homes
language plpgsql security definer set search_path='' as $$
declare h public.homes;
begin
  perform private.require_actor();
  select * into h from public.homes where id=p_home for update;
  if not found or h.lifecycle<>'active' or not coalesce(private.home_role(p_home)=any(p_roles),false)
  then raise exception using errcode='42501',message='not_found'; end if;
  return h;
end $$;
create function private.audit(p_event text,p_home uuid,p_resource uuid) returns void
language sql security definer set search_path='' as $$
  insert into private.audit_events(actor_id,home_id,event_code,resource_id)
  values(auth.uid(),p_home,p_event,p_resource)
$$;

-- Provision profiles without trusting user_metadata for permissions or lifecycle.
create function private.provision_profile() returns trigger
language plpgsql security definer set search_path='' as $$
begin insert into public.profiles(id) values(new.id); return new; end $$;
create trigger bayti_profile_after_signup after insert on auth.users
for each row execute function private.provision_profile();
insert into public.profiles(id) select id from auth.users on conflict(id) do nothing;

alter table public.profiles enable row level security;
alter table public.currency_codes enable row level security;
alter table public.homes enable row level security;
alter table public.home_members enable row level security;
alter table private.audit_events enable row level security;
alter table private.operation_receipts enable row level security;
alter table private.revoked_sessions enable row level security;
alter table private.home_invitations enable row level security;
alter table private.reauth_challenges enable row level security;
alter table private.ownership_acceptances enable row level security;
alter table private.deletion_jobs enable row level security;

revoke all on all tables in schema private from public,anon,authenticated;
revoke all on public.profiles,public.currency_codes,public.homes,public.home_members from public,anon,authenticated;
grant select on public.profiles,public.currency_codes,public.homes,public.home_members to authenticated;
create policy profile_self on public.profiles for select to authenticated using(id=private.current_actor());
create policy currency_authenticated on public.currency_codes for select to authenticated using(private.current_actor() is not null);
create policy homes_read on public.homes for select to authenticated using(private.home_role(id) in ('OWNER','ADMIN','MEMBER'));
create policy membership_read on public.home_members for select to authenticated
using(private.home_role(home_id)='OWNER' or (user_id=private.current_actor() and private.home_role(home_id) is not null));

revoke all on all functions in schema private from public,anon,authenticated;
grant execute on function private.current_actor(),private.home_role(uuid) to authenticated;
commit;
