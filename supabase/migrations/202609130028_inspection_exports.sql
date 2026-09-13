-- 7c1: a versioned, selected JSON export. PDF generation is a separate slice.
begin;
create table public.export_jobs (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  report_id uuid not null,
  requested_by uuid not null references public.profiles(id) on delete cascade,
  generation bigint not null,
  source_revision bigint not null,
  selected_scope jsonb not null,
  format text not null default 'json' check (format = 'json'),
  state text not null default 'ready' check (state = 'ready'),
  payload jsonb not null check (octet_length(payload::text) <= 4194304),
  idempotency_key uuid not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours',
  unique (home_id, requested_by, idempotency_key),
  foreign key (home_id, report_id) references public.inspection_reports(home_id, id) on delete cascade
);
create index export_jobs_expiry_idx on public.export_jobs(expires_at);
alter table public.export_jobs enable row level security;
revoke all on public.export_jobs from public, anon, authenticated;

create function public.request_inspection_export(
  p_home uuid, p_report uuid, p_revision bigint, p_items uuid[],
  p_notes boolean, p_media boolean, p_key uuid
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  h public.homes; r public.inspection_reports; j public.export_jobs;
  actor uuid := private.require_actor();
  selected uuid[]; scope jsonb; contents jsonb; item_count integer;
begin
  h := private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  if not private.can_read_inspection(p_home,p_report) then
    raise exception using errcode='42501',message='not_found';
  end if;
  select * into r from public.inspection_reports where home_id=p_home and id=p_report for share;
  if r.state <> 'finalized' then raise exception using errcode='22023',message='export_requires_finalized'; end if;
  if p_revision is distinct from r.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  if p_key is null or p_notes is null or p_media is null or p_items is null
     or cardinality(p_items) not between 1 and 500 or array_position(p_items,null) is not null then
    raise exception using errcode='22023',message='invalid_selection';
  end if;
  select array_agg(distinct x order by x) into selected from unnest(p_items) x;
  select count(*) into item_count from public.inspection_items
    where home_id=p_home and report_id=p_report and id=any(selected);
  if item_count <> cardinality(p_items) or item_count <> cardinality(selected) then
    raise exception using errcode='22023',message='invalid_selection';
  end if;
  if p_media and exists(select 1 from public.inspection_media m join public.documents d on d.id=m.document_id
      where m.report_id=p_report and m.item_id=any(selected)
      and (not coalesce(private.can_read_document(d.id),false) or d.state<>'ready' or d.sha256 is distinct from m.verified_sha256)) then
    raise exception using errcode='42501',message='media_unavailable';
  end if;
  scope := jsonb_build_object('items',to_jsonb(selected),'notes',p_notes,'media_manifest',p_media);
  -- Expiry cleanup is opportunistic; an operator can additionally run the bounded purge RPC.
  delete from public.export_jobs where home_id=p_home and requested_by=actor and expires_at<=now();
  select * into j from public.export_jobs where home_id=p_home and requested_by=actor and idempotency_key=p_key;
  if found then
    if j.report_id<>p_report or j.source_revision<>p_revision or j.selected_scope<>scope then
      raise exception using errcode='22023',message='idempotency_conflict';
    end if;
    return jsonb_build_object('id',j.id,'expires_at',j.expires_at,'format',j.format,'items',item_count);
  end if;
  if (select count(*) from public.export_jobs where home_id=p_home and requested_by=actor)>=20 then
    raise exception using errcode='22023',message='export_quota';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',i.id,'room_name',i.room_name,'asset_name',i.asset_name,'condition',i.condition,
    'photo_count', (select count(*) from public.inspection_media m where m.item_id=i.id)
  ) || case when p_notes then jsonb_build_object('notes',i.notes) else '{}'::jsonb end
    || case when p_media then jsonb_build_object('media_manifest',coalesce((select jsonb_agg(jsonb_build_object(
      'id',m.id,'document_id',m.document_id,'title',d.title,
      'sha256',encode(m.verified_sha256,'hex'),'server_received_at',m.server_received_at,
      'content_included',false
    ) order by m.server_received_at,m.id) from public.inspection_media m join public.documents d on d.id=m.document_id
      where m.item_id=i.id),'[]'::jsonb)) else '{}'::jsonb end
    order by i.sort_order,i.id),'[]'::jsonb) into contents
    from public.inspection_items i where i.report_id=p_report and i.id=any(selected);
  insert into public.export_jobs(home_id,report_id,requested_by,generation,source_revision,selected_scope,idempotency_key,payload)
  values(p_home,p_report,actor,h.deletion_generation,p_revision,scope,p_key,jsonb_build_object(
    'schema','baity.inspection-export','version',1,'label','تقرير توثيقي من التطبيق',
    'notice','وقت الاستلام والإغلاق لا يثبت وقت التقاط الصورة أو سبب الضرر. هذه نسخة مختارة وليست حكمًا على المسؤولية.',
    'home',jsonb_build_object('name',h.name,'timezone',h.timezone),
    'report',jsonb_build_object('id',r.id,'kind',r.kind,'state',r.state,'revision',r.revision,
      'created_at',r.created_at,'server_finalized_at',r.server_finalized_at,
      'corrects_report_id',case when private.can_read_inspection(p_home,r.corrects_report_id) then r.corrects_report_id end,
      'electricity_reading_kwh',r.electricity_reading_kwh::text,'water_reading_m3',r.water_reading_m3::text,
      'keys_count',r.keys_count,'remotes_count',r.remotes_count)
      || case when p_notes then jsonb_build_object('notes',r.notes) else '{}'::jsonb end,
    'selection',scope,'exported_at',now(),'items',contents,
    'omitted_items',(select count(*) from public.inspection_items where report_id=p_report)-item_count,
    'not_inspected_items',(select count(*) from public.inspection_items where report_id=p_report and id=any(selected) and condition='not_inspected'),
    'photo_files_included',false,'creator_identity_included',false
  )) returning * into j;
  perform private.audit('inspection_export_requested',p_home,j.id);
  return jsonb_build_object('id',j.id,'expires_at',j.expires_at,'format',j.format,'items',item_count);
end $$;

create function public.read_inspection_export(p_home uuid,p_export uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare j public.export_jobs; actor uuid := private.current_actor();
begin
  select * into j from public.export_jobs where home_id=p_home and id=p_export and requested_by=actor;
  if not found or j.expires_at<=now() or not private.can_read_inspection(p_home,j.report_id)
     or not exists(select 1 from public.homes h where h.id=p_home and h.lifecycle='active' and h.deletion_generation=j.generation) then
    raise exception using errcode='42501',message='export_unavailable';
  end if;
  if (j.selected_scope->>'media_manifest')::boolean and exists(
    select 1 from public.inspection_media m join public.documents d on d.id=m.document_id
    where m.report_id=j.report_id and m.item_id in (select jsonb_array_elements_text(j.selected_scope->'items')::uuid)
      and (not coalesce(private.can_read_document(d.id),false) or d.state<>'ready' or d.sha256 is distinct from m.verified_sha256)
  ) then raise exception using errcode='42501',message='export_unavailable'; end if;
  return j.payload;
end $$;

create function private.remove_home_exports() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.lifecycle<>'active' or new.deletion_generation<>old.deletion_generation then
    delete from public.export_jobs where home_id=new.id;
  end if;
  return new;
end $$;
create trigger remove_home_exports after update of lifecycle,deletion_generation on public.homes
  for each row execute function private.remove_home_exports();

create function public.purge_expired_exports() returns integer
language plpgsql security definer set search_path='' as $$
declare n integer;
begin
  delete from public.export_jobs where id in (select id from public.export_jobs where expires_at<=now() order by expires_at limit 200);
  get diagnostics n=row_count;
  return n;
end $$;
revoke all on function public.request_inspection_export(uuid,uuid,bigint,uuid[],boolean,boolean,uuid),
  public.read_inspection_export(uuid,uuid),private.remove_home_exports(),public.purge_expired_exports() from public,anon,authenticated;
grant execute on function public.request_inspection_export(uuid,uuid,bigint,uuid[],boolean,boolean,uuid),public.read_inspection_export(uuid,uuid) to authenticated;
grant execute on function public.purge_expired_exports() to service_role;
commit;
