begin;
create table private.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  installation_id uuid not null unique,
  session_id uuid not null,
  platform text not null check(platform in ('android','ios')),
  encrypted_token jsonb,
  token_hash text check(token_hash ~ '^[0-9a-f]{64}$'),
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz,
  check((revoked_at is null)=(encrypted_token is not null and token_hash is not null)),
  check(encrypted_token is null or (jsonb_typeof(encrypted_token)='object'
    and encrypted_token->>'version'='aes-gcm-v1'
    and encrypted_token->>'key_id' ~ '^[A-Za-z0-9_-]{1,32}$'
    and length(encrypted_token->>'nonce')=16
    and length(encrypted_token->>'ciphertext') between 64 and 5500))
);
create unique index device_token_active_unique on private.device_tokens(token_hash) where revoked_at is null;
create index device_tokens_user_idx on private.device_tokens(user_id,last_seen_at);
alter table private.device_tokens enable row level security;
revoke all on private.device_tokens from public,anon,authenticated;

create function private.device_session_live(p_user uuid,p_session uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.profiles p join auth.sessions s on s.user_id=p.id
    where p.id=p_user and p.status='active' and s.id=p_session
      and not exists(select 1 from private.revoked_sessions r where r.session_id=p_session))
$$;
revoke all on function private.device_session_live(uuid,uuid) from public,anon,authenticated;

-- Called only by a gateway that verified the access token with Supabase Auth
-- and encrypted the FCM token using a key outside the database.
create function public.register_notification_device(p_actor uuid,p_session uuid,p_installation uuid,
  p_platform text,p_envelope jsonb,p_hash text) returns uuid
language plpgsql security definer set search_path='' as $$
declare existing private.device_tokens; result uuid;
begin
  perform 1 from public.profiles where id=p_actor for update;
  if not private.device_session_live(p_actor,p_session) then
    raise exception using errcode='42501',message='access_denied'; end if;
  if p_installation is null or p_platform is null or p_platform not in ('android','ios')
    or p_hash is null or p_hash !~ '^[0-9a-f]{64}$' or p_envelope is null
    or jsonb_typeof(p_envelope)<>'object' or p_envelope->>'version' is distinct from 'aes-gcm-v1'
    or coalesce(p_envelope->>'key_id','') !~ '^[A-Za-z0-9_-]{1,32}$'
    or coalesce(p_envelope->>'nonce','') !~ '^[A-Za-z0-9+/]{16}$'
    or coalesce(length(p_envelope->>'ciphertext'),0) not between 64 and 5500
    then raise exception using errcode='22023',message='invalid_device'; end if;
  -- Retain only bounded metadata; revoked ciphertext is erased immediately.
  update private.device_tokens set revoked_at=now(),encrypted_token=null,token_hash=null
    where revoked_at is null and (user_id=p_actor or installation_id=p_installation or token_hash=p_hash)
      and (not private.device_session_live(user_id,session_id) or last_seen_at<now()-interval '90 days');
  delete from private.device_tokens where user_id=p_actor and revoked_at<now()-interval '30 days';
  select * into existing from private.device_tokens where installation_id=p_installation for update;
  if found and existing.user_id=p_actor and existing.session_id=p_session and existing.revoked_at is not null then
    raise exception using errcode='42501',message='device_requires_new_session'; end if;
  if found and existing.user_id<>p_actor and existing.revoked_at is null then
    raise exception using errcode='42501',message='device_conflict'; end if;
  if exists(select 1 from private.device_tokens where token_hash=p_hash and revoked_at is null
      and installation_id<>p_installation) then
    raise exception using errcode='42501',message='device_conflict'; end if;
  if (existing.id is null or existing.user_id<>p_actor)
      and (select count(*) from private.device_tokens where user_id=p_actor)>=20 then
    raise exception using errcode='22023',message='device_limit'; end if;
  insert into private.device_tokens(user_id,installation_id,session_id,platform,encrypted_token,token_hash)
    values(p_actor,p_installation,p_session,p_platform,p_envelope,p_hash)
    on conflict(installation_id) do update set user_id=excluded.user_id,session_id=excluded.session_id,
      platform=excluded.platform,encrypted_token=excluded.encrypted_token,token_hash=excluded.token_hash,
      last_seen_at=now(),revoked_at=null
    where device_tokens.user_id=p_actor or device_tokens.revoked_at is not null
    returning id into result;
  if result is null then raise exception using errcode='42501',message='device_conflict'; end if;
  return result;
end $$;
revoke all on function public.register_notification_device(uuid,uuid,uuid,text,jsonb,text) from public,anon,authenticated;
grant execute on function public.register_notification_device(uuid,uuid,uuid,text,jsonb,text) to service_role;

create function private.revoke_session_devices() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  update private.device_tokens set revoked_at=now(),encrypted_token=null,token_hash=null
    where session_id=new.session_id and revoked_at is null;
  return new;
end $$;
revoke all on function private.revoke_session_devices() from public,anon,authenticated;
create trigger revoked_session_devices after insert on private.revoked_sessions
  for each row execute function private.revoke_session_devices();

create function public.list_my_notification_devices() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'platform',d.platform,
    'last_seen_at',d.last_seen_at,'active',d.revoked_at is null
      and private.device_session_live(d.user_id,d.session_id) and d.last_seen_at>=now()-interval '90 days')
    order by d.last_seen_at desc,d.id),'[]'::jsonb) into result
    from private.device_tokens d where d.user_id=actor;
  return result;
end $$;
create function public.revoke_notification_device(p_device uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.require_actor();
begin
  update private.device_tokens set revoked_at=coalesce(revoked_at,now()),encrypted_token=null,token_hash=null
    where id=p_device and user_id=actor;
  return found;
end $$;
revoke all on function public.list_my_notification_devices(),public.revoke_notification_device(uuid) from public,anon;
grant execute on function public.list_my_notification_devices(),public.revoke_notification_device(uuid) to authenticated;

create function public.resolve_notification_devices(p_id uuid,p_lease uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare n public.notifications; home uuid; result jsonb;
begin
  select home_id into home from public.notifications where id=p_id;
  perform 1 from public.homes where id=home for update;
  select * into n from public.notifications where id=p_id for update;
  if not found or n.state<>'sending' or n.lease_token is distinct from p_lease or n.leased_until<=now() then return '[]'; end if;
  if not private.check_notification(p_id) then return '[]'; end if;
  update private.device_tokens set revoked_at=now(),encrypted_token=null,token_hash=null
    where user_id=n.recipient_id and revoked_at is null and
      (not private.device_session_live(user_id,session_id) or last_seen_at<now()-interval '90 days');
  select coalesce(jsonb_agg(jsonb_build_object('device',d.id,'actor',d.user_id,'session',d.session_id,
    'installation',d.installation_id,'platform',d.platform,'envelope',d.encrypted_token) order by d.id),'[]'::jsonb)
    into result from private.device_tokens d where d.user_id=n.recipient_id and d.revoked_at is null;
  return result;
end $$;
revoke all on function public.resolve_notification_devices(uuid,uuid) from public,anon,authenticated;
grant execute on function public.resolve_notification_devices(uuid,uuid) to service_role;
commit;
