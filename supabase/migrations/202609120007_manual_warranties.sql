-- Phase 4a: manual warranty records. Evidence/document FKs are added only when
-- their tables ship. No client can claim source verification in this slice.
begin;

create table public.warranties (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  asset_id uuid not null,
  provider text check (provider is null or char_length(btrim(provider)) between 1 and 120),
  coverage_scope text not null check (char_length(btrim(coverage_scope)) between 1 and 200),
  term_kind text not null check (term_kind in ('fixed','lifetime','unknown')),
  start_date date check (start_date is null or start_date between date '1900-01-01' and date '9999-12-31'),
  end_date date check (end_date is null or end_date between date '1900-01-01' and date '9999-12-31'),
  coverage_notes text check (char_length(coverage_notes) <= 2000),
  claim_contact text check (char_length(claim_contact) <= 240),
  verified_status text not null default 'unverified' check (verified_status in ('unverified','user_verified')),
  verified_by uuid references public.profiles(id) on delete set null,
  verified_at timestamptz,
  revision bigint not null default 1 check (revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  updated_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(home_id,id),
  foreign key(home_id,asset_id) references public.assets(home_id,id) on delete restrict,
  check ((term_kind='fixed' and end_date is not null) or (term_kind in ('lifetime','unknown') and end_date is null)),
  check (start_date is null or end_date is null or end_date >= start_date),
  check ((verified_status='unverified' and verified_at is null and verified_by is null)
    or (verified_status='user_verified' and verified_at is not null))
);
create index warranties_home_asset_idx on public.warranties(home_id,asset_id,id);
alter table public.warranties enable row level security;
revoke all on public.warranties from public,anon,authenticated;
grant select on public.warranties to authenticated;
create policy warranties_read on public.warranties for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));

create function public.list_asset_warranties(p_home uuid, p_asset uuid)
returns setof public.warranties language sql stable security definer set search_path='' as $$
  select w.* from public.warranties w
  where w.home_id=p_home and w.asset_id=p_asset
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by w.created_at,w.id limit 50
$$;

-- A single payload allowlist keeps creation and correction validation identical.
-- Updating a record requires explicit re-confirmation; old verification is not
-- silently carried to changed dates, contact details or coverage terms.
create function public.save_warranty(p_home uuid, p_asset uuid, p_warranty uuid,
  p_revision bigint, p_fields jsonb, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea; receipt private.operation_receipts;
  current_revision bigint; confirmed boolean;
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_fields is null or jsonb_typeof(p_fields)<>'object'
    or octet_length(p_fields::text)>12000 then
    raise exception using errcode='22023',message='invalid_input';
  end if;
  if exists(select 1 from jsonb_each(p_fields) f where
    f.key not in ('provider','coverage_scope','term_kind','start_date','end_date','coverage_notes','claim_contact','user_confirmed')
    or (f.key<>'user_confirmed' and jsonb_typeof(f.value) not in ('string','null'))
    or (f.key='user_confirmed' and jsonb_typeof(f.value)<>'boolean')) then
    raise exception using errcode='22023',message='invalid_input';
  end if;
  if (p_warranty is null and p_revision is not null) or (p_warranty is not null and p_revision is null)
    or not coalesce((p_fields->>'coverage_scope') ~ '[^[:space:]]',false)
    or not coalesce((p_fields->>'term_kind') in ('fixed','lifetime','unknown'),false)
    or exists(select 1 from jsonb_each_text(p_fields) f where f.key in ('start_date','end_date')
      and f.value is not null and f.value !~ '^\d{4}-\d{2}-\d{2}$') then
    raise exception using errcode='22023',message='invalid_input';
  end if;
  request := sha256(convert_to(jsonb_build_array(p_home,p_asset,p_warranty,p_revision,p_fields)::text,'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id=actor and operation='save_warranty' and key=p_key;
  if found then
    if receipt.request_hash<>request then raise exception using errcode='22023',message='idempotency_conflict'; end if;
    return receipt.result_id;
  end if;
  if not exists(select 1 from public.assets where home_id=p_home and id=p_asset) then
    raise exception using errcode='42501',message='not_found';
  end if;
  confirmed := coalesce((p_fields->>'user_confirmed')::boolean,false);
  if p_warranty is null then
    if (select count(*) from public.warranties where home_id=p_home and asset_id=p_asset)>=50 then
      raise exception using errcode='22023',message='warranty_limit';
    end if;
    insert into public.warranties(home_id,asset_id,provider,coverage_scope,term_kind,start_date,end_date,
      coverage_notes,claim_contact,verified_status,verified_by,verified_at,created_by,updated_by)
    values(p_home,p_asset,nullif(btrim(p_fields->>'provider'),''),btrim(p_fields->>'coverage_scope'),
      p_fields->>'term_kind',(p_fields->>'start_date')::date,(p_fields->>'end_date')::date,
      nullif(btrim(p_fields->>'coverage_notes'),''),nullif(btrim(p_fields->>'claim_contact'),''),
      case when confirmed then 'user_verified' else 'unverified' end,
      case when confirmed then actor end,case when confirmed then now() end,actor,actor)
    returning id into result;
  else
    select revision into current_revision from public.warranties
      where home_id=p_home and asset_id=p_asset and id=p_warranty for update;
    if not found then raise exception using errcode='42501',message='not_found'; end if;
    if p_revision is distinct from current_revision then
      raise exception using errcode='40001',message='revision_conflict';
    end if;
    update public.warranties set provider=nullif(btrim(p_fields->>'provider'),''),
      coverage_scope=btrim(p_fields->>'coverage_scope'),term_kind=p_fields->>'term_kind',
      start_date=(p_fields->>'start_date')::date,end_date=(p_fields->>'end_date')::date,
      coverage_notes=nullif(btrim(p_fields->>'coverage_notes'),''),claim_contact=nullif(btrim(p_fields->>'claim_contact'),''),
      verified_status=case when confirmed then 'user_verified' else 'unverified' end,
      verified_by=case when confirmed then actor end,verified_at=case when confirmed then now() end,
      revision=revision+1,updated_by=actor,updated_at=now()
    where id=p_warranty returning id into result;
  end if;
  insert into private.operation_receipts values(actor,'save_warranty',p_key,request,result,now());
  perform private.audit(case when p_warranty is null then 'warranty_created' else 'warranty_updated' end,p_home,result);
  return result;
end $$;

create function public.delete_warranty(p_home uuid,p_warranty uuid,p_revision bigint,p_key uuid)
returns void language plpgsql security definer set search_path='' as $$
declare actor uuid; current_revision bigint; request bytea; receipt private.operation_receipts;
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN']);
  actor := private.current_actor();
  if p_key is null then raise exception using errcode='22023',message='invalid_input'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home,p_warranty,p_revision)::text,'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id=actor and operation='delete_warranty' and key=p_key;
  if found then
    if receipt.request_hash<>request then raise exception using errcode='22023',message='idempotency_conflict'; end if;
    return;
  end if;
  select revision into current_revision from public.warranties where home_id=p_home and id=p_warranty for update;
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  if p_revision is distinct from current_revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  delete from public.warranties where id=p_warranty;
  insert into private.operation_receipts values(actor,'delete_warranty',p_key,request,p_warranty,now());
  perform private.audit('warranty_deleted',p_home,p_warranty);
end $$;

-- Preserve the existing error contract for older clients, now that assets can
-- carry warranty history. Retirement remains available without destroying it.
create or replace function public.delete_asset(p_home uuid, p_asset uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN']);
  if exists(select 1 from public.assets where home_id=p_home and replaced_by_id=p_asset)
    or exists(select 1 from public.warranties where home_id=p_home and asset_id=p_asset)
  then raise exception using errcode='23503',message='asset_referenced'; end if;
  delete from public.assets where id=p_asset and home_id=p_home;
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  perform private.audit('asset_deleted',p_home,p_asset);
end $$;

revoke all on function public.list_asset_warranties(uuid,uuid),
  public.save_warranty(uuid,uuid,uuid,bigint,jsonb,uuid),public.delete_warranty(uuid,uuid,bigint,uuid) from public,anon;
grant execute on function public.list_asset_warranties(uuid,uuid),
  public.save_warranty(uuid,uuid,uuid,bigint,jsonb,uuid),public.delete_warranty(uuid,uuid,bigint,uuid) to authenticated;
commit;
