-- Phase 4b document control plane. Storage paths never reach an app role.
begin;
create table public.documents (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete restrict,
  title text not null check(char_length(btrim(title)) between 1 and 120),
  kind text not null check(kind in ('invoice','warranty','manual','contract','maintenance_receipt','insurance','inspection_report','other')),
  bucket text not null default 'bayti-private' check(bucket='bayti-private'),
  object_key text not null unique default gen_random_uuid()::text,
  state text not null default 'reserved' check(state in ('reserved','quarantined','scanning','ready','rejected','deleting')),
  byte_size bigint not null check(byte_size between 1 and 20971520),
  detected_mime text check(detected_mime in ('image/jpeg','image/png','application/pdf')),
  sha256 bytea check(sha256 is null or octet_length(sha256)=32),
  page_count integer check(page_count between 1 and 100),
  revision bigint not null default 1,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  original_preserved boolean not null default false,
  unique(home_id,id),
  check(state<>'ready' or (sha256 is not null and detected_mime is not null and page_count is not null))
);
create index documents_home_idx on public.documents(home_id,created_at,id);

create table private.upload_intents (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  document_id uuid not null unique,
  actor_id uuid not null references public.profiles(id) on delete restrict,
  session_id uuid not null,
  expected_bytes bigint not null check(expected_bytes between 1 and 20971520),
  claimed_mime text not null check(claimed_mime in ('image/jpeg','image/png','application/pdf')),
  state text not null default 'reserved' check(state in ('reserved','receiving','received','cancelled')),
  expires_at timestamptz not null default now()+interval '5 minutes',
  deletion_generation bigint not null,
  idempotency_key uuid not null,
  foreign key(home_id,document_id) references public.documents(home_id,id) on delete cascade,
  unique(actor_id,idempotency_key)
);
create index upload_intents_expiry_idx on private.upload_intents(expires_at);

create table private.outbox_jobs (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  document_id uuid not null references public.documents(id) on delete cascade,
  kind text not null check(kind in ('scan_document','purge_document')),
  generation bigint not null,
  state text not null default 'queued' check(state in ('queued','leased','complete')),
  lease_token uuid,
  leased_until timestamptz,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  unique(document_id,kind)
);
create index document_jobs_queue_idx on private.outbox_jobs(kind,state,leased_until,created_at);

create table public.consent_events (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  document_id uuid references public.documents(id) on delete set null,
  purpose text not null check(purpose='document_upload'),
  policy_version text not null check(policy_version='document-upload-v1'),
  occurred_at timestamptz not null default now()
);
create table public.evidence_sources (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  document_id uuid not null,
  locator text check(char_length(locator)<=200),
  evidence_kind text not null default 'user_document' check(evidence_kind='user_document'),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(home_id,id),
  foreign key(home_id,document_id) references public.documents(home_id,id) on delete restrict
);
create table public.document_links (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  document_id uuid not null,
  asset_id uuid,
  warranty_id uuid,
  foreign key(home_id,document_id) references public.documents(home_id,id) on delete cascade,
  foreign key(home_id,asset_id) references public.assets(home_id,id) on delete restrict,
  foreign key(home_id,warranty_id) references public.warranties(home_id,id) on delete restrict,
  check(num_nonnulls(asset_id,warranty_id)=1)
);
create unique index document_asset_link_unique on public.document_links(document_id,asset_id) where asset_id is not null;
create unique index document_warranty_link_unique on public.document_links(document_id,warranty_id) where warranty_id is not null;

alter table private.member_resource_scopes alter column asset_id drop not null;
alter table private.member_resource_scopes add column document_id uuid;
alter table private.member_resource_scopes add foreign key(home_id,document_id) references public.documents(home_id,id) on delete cascade;
alter table private.member_resource_scopes add check(num_nonnulls(asset_id,document_id)=1);
create unique index document_member_scope_unique on private.member_resource_scopes(home_id,member_id,document_id) where document_id is not null;
alter table public.warranties add column provenance_id uuid;
alter table public.warranties add foreign key(home_id,provenance_id) references public.evidence_sources(home_id,id) on delete restrict;
alter table public.assets add column provenance_id uuid;
alter table public.assets add foreign key(home_id,provenance_id) references public.evidence_sources(home_id,id) on delete restrict;
alter table public.asset_identifiers add column provenance_id uuid;
alter table public.asset_identifiers add foreign key(home_id,provenance_id) references public.evidence_sources(home_id,id) on delete restrict;

alter table public.documents enable row level security;
alter table public.document_links enable row level security;
alter table public.evidence_sources enable row level security;
alter table public.consent_events enable row level security;
alter table private.upload_intents enable row level security;
alter table private.outbox_jobs enable row level security;
revoke all on public.documents,public.document_links,public.evidence_sources,public.consent_events,
  private.upload_intents,private.outbox_jobs from public,anon,authenticated;
grant select on public.consent_events to authenticated;
create policy own_consent_read on public.consent_events for select to authenticated
  using(user_id=private.current_actor() and private.home_role(home_id) is not null);

create function private.can_read_document(p_document uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.documents d where d.id=p_document and d.state<>'deleting'
    and private.home_role(d.home_id) is not null and (
      private.home_role(d.home_id) in ('OWNER','ADMIN')
      or (private.home_role(d.home_id)='MEMBER' and d.created_by=private.current_actor())
      or (d.state='ready' and exists(select 1 from private.member_resource_scopes s
        where s.document_id=d.id and s.member_id=private.current_actor()))))
$$;
revoke all on function private.can_read_document(uuid) from public,anon,authenticated;

-- Storage and the scanner must be configured before intake is enabled. The
-- default is deliberately off, enforced on the server as well as in the UI.
insert into public.feature_flags(key,enabled) values('private_document_upload',false);

create function public.request_document_upload(p_home uuid,p_title text,p_kind text,
  p_bytes bigint,p_mime text,p_consent text,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare h public.homes; actor uuid; request bytea; receipt private.operation_receipts;
  doc uuid; intent uuid;
begin
  h:=private.lock_home(p_home,array['OWNER','ADMIN','MEMBER']); actor:=private.current_actor();
  if not exists(select 1 from public.feature_flags where key='private_document_upload' and enabled)
  then raise exception using errcode='55000',message='upload_unavailable'; end if;
  if p_key is null or p_consent is distinct from 'document-upload-v1' or p_title is null
    or p_kind is null or p_bytes is null or p_bytes<1 or p_bytes>20971520
    or p_mime is null or p_mime not in ('image/jpeg','image/png','application/pdf')
    or (p_mime<>'application/pdf' and p_bytes>15728640)
  then raise exception using errcode='22023',message='invalid_input'; end if;
  request:=sha256(convert_to(jsonb_build_array(p_home,btrim(p_title),p_kind,p_bytes,p_mime,p_consent)::text,'UTF8'));
  select * into receipt from private.operation_receipts where actor_id=actor and operation='request_document_upload' and key=p_key;
  if found then
    if receipt.request_hash<>request then raise exception using errcode='22023',message='idempotency_conflict'; end if;
    return receipt.result_id;
  end if;
  -- Reservations continue consuming quota until storage purge is confirmed.
  if (select count(*) from public.documents where home_id=p_home)>=500
    or (select coalesce(sum(byte_size),0) from public.documents where home_id=p_home)+p_bytes>1073741824
  then raise exception using errcode='22023',message='document_quota'; end if;
  insert into public.documents(home_id,title,kind,byte_size,created_by)
    values(p_home,btrim(p_title),p_kind,p_bytes,actor) returning id into doc;
  insert into private.upload_intents(home_id,document_id,actor_id,session_id,expected_bytes,claimed_mime,deletion_generation,idempotency_key)
    values(p_home,doc,actor,(auth.jwt()->>'session_id')::uuid,p_bytes,p_mime,h.deletion_generation,p_key) returning id into intent;
  insert into public.consent_events(home_id,user_id,document_id,purpose,policy_version)
    values(p_home,actor,doc,'document_upload',p_consent);
  insert into private.operation_receipts values(actor,'request_document_upload',p_key,request,intent,now());
  perform private.audit('document_upload_reserved',p_home,doc);
  return intent;
end $$;

create function public.list_documents(p_home uuid,p_after uuid default null) returns table(id uuid,title text,kind text,state text,byte_size bigint,revision bigint)
language sql stable security definer set search_path='' as $$
  select d.id,d.title,d.kind,d.state,d.byte_size,d.revision from public.documents d
    where d.home_id=p_home and (p_after is null or d.id>p_after) and private.can_read_document(d.id)
    order by d.id limit 100
$$;
create function public.grant_document_scope(p_home uuid,p_member uuid,p_document uuid,p_allow boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN']);
  if not exists(select 1 from public.documents where home_id=p_home and id=p_document and state='ready')
    or not exists(select 1 from public.home_members where home_id=p_home and user_id=p_member)
    or p_allow is null then raise exception using errcode='42501',message='not_found'; end if;
  if p_allow then
    insert into private.member_resource_scopes(home_id,member_id,document_id,granted_by)
      values(p_home,p_member,p_document,private.current_actor()) on conflict do nothing;
  else delete from private.member_resource_scopes where home_id=p_home and member_id=p_member and document_id=p_document;
  end if;
  perform private.audit('document_scope_changed',p_home,p_document);
end $$;

-- Linking is separate from sharing. In particular, linking an owner's invoice
-- to a household asset does not expose it to all household members.
create function public.link_document(p_home uuid,p_document uuid,p_asset uuid,p_warranty uuid,p_link boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN','MEMBER']);
  if num_nonnulls(p_asset,p_warranty)<>1 or p_link is null then raise exception using errcode='22023',message='invalid_input'; end if;
  if not private.can_read_document(p_document) or not exists(select 1 from public.documents where id=p_document and home_id=p_home and state='ready')
  then raise exception using errcode='42501',message='not_found'; end if;
  if p_link then
    insert into public.document_links(home_id,document_id,asset_id,warranty_id) values(p_home,p_document,p_asset,p_warranty) on conflict do nothing;
  else
    if private.home_role(p_home) not in ('OWNER','ADMIN') then raise exception using errcode='42501',message='not_found'; end if;
    delete from public.document_links where home_id=p_home and document_id=p_document
      and asset_id is not distinct from p_asset and warranty_id is not distinct from p_warranty;
  end if;
  perform private.audit('document_link_changed',p_home,p_document);
end $$;

-- Privileged gateway calls only: caller identity is verified with Auth before
-- passing these arguments. SQL rechecks the live session, membership and state.
create function private.document_identity(p_actor uuid,p_session uuid) returns void
language plpgsql set search_path='' as $$
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',p_actor,'session_id',p_session)::text,true);
  if private.current_actor() is null then raise exception using errcode='42501',message='not_found'; end if;
end $$;
revoke all on function private.document_identity(uuid,uuid) from public,anon,authenticated;

create function public.begin_document_ingress(p_actor uuid,p_session uuid,p_intent uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare i private.upload_intents; h public.homes; d public.documents;
begin
  perform private.document_identity(p_actor,p_session);
  select * into i from private.upload_intents where id=p_intent;
  h:=private.lock_home(i.home_id,array['OWNER','ADMIN','MEMBER']);
  select * into i from private.upload_intents where id=p_intent for update;
  if i.actor_id is distinct from p_actor or i.session_id is distinct from p_session or i.state<>'reserved'
    or i.expires_at<=now() or i.deletion_generation<>h.deletion_generation
    or not exists(select 1 from public.feature_flags where key='private_document_upload' and enabled)
  then raise exception using errcode='42501',message='not_found'; end if;
  select * into d from public.documents where id=i.document_id;
  if d.state<>'reserved' then raise exception using errcode='42501',message='not_found'; end if;
  update private.upload_intents set state='receiving' where id=p_intent;
  return jsonb_build_object('document',d.id,'bucket',d.bucket,'key',d.object_key,'bytes',i.expected_bytes,'mime',i.claimed_mime);
end $$;

create function public.finish_document_ingress(p_actor uuid,p_session uuid,p_intent uuid,p_bytes bigint,p_hash text) returns void
language plpgsql security definer set search_path='' as $$
declare i private.upload_intents; h public.homes;
begin
  perform private.document_identity(p_actor,p_session);
  select * into i from private.upload_intents where id=p_intent;
  h:=private.lock_home(i.home_id,array['OWNER','ADMIN','MEMBER']);
  select * into i from private.upload_intents where id=p_intent for update;
  if i.actor_id is distinct from p_actor or i.session_id is distinct from p_session or i.state<>'receiving'
    or i.expires_at<=now() or i.deletion_generation<>h.deletion_generation
    or p_bytes is distinct from i.expected_bytes or p_hash is null or p_hash !~ '^[a-f0-9]{64}$'
  then raise exception using errcode='42501',message='not_found'; end if;
  update public.documents set state='quarantined',sha256=decode(p_hash,'hex'),revision=revision+1
    where id=i.document_id and state='reserved';
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  update private.upload_intents set state='received' where id=p_intent;
  insert into private.outbox_jobs(home_id,document_id,kind,generation) values(i.home_id,i.document_id,'scan_document',h.deletion_generation);
  perform private.audit('document_received',i.home_id,i.document_id);
end $$;

create function public.resolve_document_content(p_actor uuid,p_session uuid,p_document uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare d public.documents;
begin
  perform private.document_identity(p_actor,p_session);
  select * into d from public.documents where id=p_document;
  perform 1 from public.homes where id=d.home_id for share;
  select * into d from public.documents where id=p_document;
  if not private.can_read_document(p_document) or d.state is distinct from 'ready'
  then raise exception using errcode='42501',message='not_found'; end if;
  perform private.audit('document_content_opened',d.home_id,d.id);
  return jsonb_build_object('bucket',d.bucket,'key',d.object_key,'bytes',d.byte_size,'mime',d.detected_mime,'sha256',encode(d.sha256,'hex'));
end $$;

revoke all on function public.request_document_upload(uuid,text,text,bigint,text,text,uuid),public.list_documents(uuid,uuid),
 public.grant_document_scope(uuid,uuid,uuid,boolean),public.link_document(uuid,uuid,uuid,uuid,boolean) from public,anon;
grant execute on function public.request_document_upload(uuid,text,text,bigint,text,text,uuid),public.list_documents(uuid,uuid),
 public.grant_document_scope(uuid,uuid,uuid,boolean),public.link_document(uuid,uuid,uuid,uuid,boolean) to authenticated;
revoke all on function public.begin_document_ingress(uuid,uuid,uuid),public.finish_document_ingress(uuid,uuid,uuid,bigint,text),
 public.resolve_document_content(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.begin_document_ingress(uuid,uuid,uuid),public.finish_document_ingress(uuid,uuid,uuid,bigint,text),
 public.resolve_document_content(uuid,uuid,uuid) to service_role;
commit;
