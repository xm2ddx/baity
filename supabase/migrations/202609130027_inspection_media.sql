-- Phase 7b: photos as evidence inside an inspection report.
--
-- A photo is an ordinary private document (uploaded, hashed by the gateway,
-- scanned) that an inspection item points at. Rules from INSPECTIONS.md and
-- DATABASE.md enforced here:
--   * the server copies the document's own hash when the photo is attached, and
--     finalisation refuses a document whose content no longer matches it;
--   * a report cannot be finalized while a photo is still being scanned, or
--     after one was rejected — the gap is visible, never silently dropped;
--   * after finalisation, photos are as fixed as the notes;
--   * a document attached to an inspection cannot be deleted from under it.
begin;

create table public.inspection_media (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  report_id uuid not null,
  item_id uuid not null,
  document_id uuid not null,
  -- Chosen by the app, so a retried attach returns the first row.
  client_media_id uuid not null,
  -- The phone's clock is not evidence; kept only as the app reported it.
  device_captured_at timestamptz,
  server_received_at timestamptz not null default now(),
  verified_sha256 bytea not null check (octet_length(verified_sha256) = 32),
  created_by uuid references public.profiles(id) on delete set null,
  unique (report_id, client_media_id),
  unique (item_id, document_id),
  foreign key (home_id, report_id, item_id)
    references public.inspection_items(home_id, report_id, id) on delete cascade,
  -- Purging a document (only reachable for a home being deleted, see
  -- delete_document below) takes its photo rows with it.
  foreign key (home_id, document_id) references public.documents(home_id, id) on delete cascade
);
create index inspection_media_item_idx on public.inspection_media(item_id, server_received_at, id);
create index inspection_media_document_idx on public.inspection_media(document_id);

alter table public.inspection_media enable row level security;
revoke all on public.inspection_media from public, anon, authenticated;

create function private.guard_finalized_inspection_media() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_state text;
begin
  if tg_op = 'INSERT' then
    if exists(select 1 from public.inspection_reports r
      where r.id = new.report_id and r.state = 'finalized') then
      raise exception using errcode='22023', message='inspection_finalized';
    end if;
    return new;
  end if;
  select r.state into v_state from public.inspection_reports r where r.id = old.report_id;
  if v_state is distinct from 'finalized' then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if not exists(select 1 from public.homes h where h.id = old.home_id and h.lifecycle = 'active') then
      return old;
    end if;
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  if (new.id, new.home_id, new.report_id, new.item_id, new.document_id, new.client_media_id,
      new.device_captured_at, new.server_received_at, new.verified_sha256)
     is distinct from
     (old.id, old.home_id, old.report_id, old.item_id, old.document_id, old.client_media_id,
      old.device_captured_at, old.server_received_at, old.verified_sha256)
     or (new.created_by is distinct from old.created_by and new.created_by is not null)
  then
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  return new;
end $$;
revoke all on function private.guard_finalized_inspection_media() from public, anon, authenticated;
create trigger inspection_media_finalized_guard before insert or update or delete on public.inspection_media
  for each row execute function private.guard_finalized_inspection_media();

/*
 * Attaches an uploaded document to an item of a draft. The document may still
 * be scanning; finalisation waits for it. Returns the photo's id.
 */
create function public.attach_inspection_media(p_home uuid, p_report uuid, p_item uuid,
  p_document uuid, p_client_media uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  existing public.inspection_media;
  d public.documents;
  result uuid;
begin
  perform private.lock_inspection_draft(p_home, p_report, null);
  if p_client_media is null or p_item is null or p_document is null then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  select * into existing from public.inspection_media
    where report_id = p_report and client_media_id = p_client_media;
  if found then
    if existing.item_id <> p_item or existing.document_id <> p_document then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return existing.id;
  end if;
  if not exists(select 1 from public.inspection_items
      where id = p_item and report_id = p_report and home_id = p_home) then
    raise exception using errcode='42501', message='not_found';
  end if;
  select * into d from public.documents where id = p_document and home_id = p_home;
  if not found or not coalesce(private.can_read_document(p_document), false) then
    raise exception using errcode='42501', message='not_found';
  end if;
  -- Only content the gateway received and hashed can be evidence.
  if d.state not in ('quarantined','scanning','ready') or d.sha256 is null then
    raise exception using errcode='22023', message='media_not_usable';
  end if;
  if exists(select 1 from public.inspection_media where item_id = p_item and document_id = p_document) then
    raise exception using errcode='22023', message='media_exists';
  end if;
  if (select count(*) from public.inspection_media where item_id = p_item) >= 20
     or (select count(*) from public.inspection_media where report_id = p_report) >= 500 then
    raise exception using errcode='22023', message='media_limit';
  end if;
  insert into public.inspection_media(home_id, report_id, item_id, document_id, client_media_id,
    verified_sha256, created_by)
  values (p_home, p_report, p_item, p_document, p_client_media, d.sha256, private.current_actor())
  returning id into result;
  update public.inspection_reports set expected_media_count = expected_media_count + 1,
    updated_at = now()
  where id = p_report;
  perform private.audit('inspection_media_attached', p_home, result);
  return result;
end $$;

-- Removes a photo from a draft. The document itself stays in the home's documents.
create function public.remove_inspection_media(p_home uuid, p_report uuid, p_media uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_inspection_draft(p_home, p_report, null);
  delete from public.inspection_media where id = p_media and report_id = p_report and home_id = p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  update public.inspection_reports set expected_media_count = expected_media_count - 1,
    updated_at = now()
  where id = p_report;
  perform private.audit('inspection_media_removed', p_home, p_media);
end $$;

revoke all on function
  public.attach_inspection_media(uuid,uuid,uuid,uuid,uuid),
  public.remove_inspection_media(uuid,uuid,uuid) from public, anon;
grant execute on function
  public.attach_inspection_media(uuid,uuid,uuid,uuid,uuid),
  public.remove_inspection_media(uuid,uuid,uuid) to authenticated;

/*
 * Replaces 7a's version: a report now closes only when every photo it expects
 * was scanned clean and still matches the hash taken when it was attached.
 */
create or replace function public.finalize_inspection(p_home uuid, p_report uuid, p_revision bigint)
returns timestamptz language plpgsql security definer set search_path='' as $$
declare
  r public.inspection_reports;
  v_role text;
  v_at timestamptz;
  v_total integer;
  v_rejected integer;
  v_pending integer;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  v_role := private.home_role(p_home);
  select * into r from public.inspection_reports
    where id = p_report and home_id = p_home for update;
  if not found or not (v_role in ('OWNER','ADMIN') or r.creator_id = private.current_actor()) then
    raise exception using errcode='42501', message='not_found';
  end if;
  if r.state = 'finalized' then
    if p_revision = r.revision - 1 then return r.server_finalized_at; end if;
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  if p_revision is distinct from r.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  if not exists(select 1 from public.inspection_items where report_id = p_report) then
    raise exception using errcode='22023', message='inspection_empty';
  end if;
  select count(*),
    count(*) filter (where d.state in ('rejected','deleting')
      or (d.state = 'ready' and d.sha256 is distinct from m.verified_sha256)),
    count(*) filter (where d.state in ('reserved','quarantined','scanning'))
  into v_total, v_rejected, v_pending
  from public.inspection_media m join public.documents d on d.id = m.document_id
  where m.report_id = p_report;
  if v_total <> r.expected_media_count then
    raise exception using errcode='22023', message='media_count_mismatch';
  end if;
  if v_rejected > 0 then
    raise exception using errcode='22023', message='media_rejected';
  end if;
  if v_pending > 0 then
    raise exception using errcode='22023', message='media_pending';
  end if;
  v_at := now();
  update public.inspection_reports set state = 'finalized', server_finalized_at = v_at,
    revision = revision + 1, updated_at = v_at
  where id = p_report;
  perform private.audit('inspection_finalized', p_home, p_report);
  return v_at;
end $$;

-- Replaces 7a's version: a correction also carries the original's photos, with
-- the time the server first received them.
create or replace function public.start_inspection_correction(p_home uuid, p_report uuid, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  request bytea;
  receipt private.operation_receipts;
  original public.inspection_reports;
  v_item public.inspection_items;
  v_new_item uuid;
  result uuid;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  actor := private.current_actor();
  if p_key is null then raise exception using errcode='22023', message='invalid_input'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_report)::text, 'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'start_inspection_correction' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  select * into original from public.inspection_reports where id = p_report and home_id = p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if original.state <> 'finalized' then
    raise exception using errcode='22023', message='correction_needs_finalized';
  end if;
  if (select count(*) from public.inspection_reports
      where home_id = p_home and state <> 'finalized') >= 20 then
    raise exception using errcode='22023', message='draft_limit';
  end if;
  insert into public.inspection_reports(home_id, kind, creator_id, compared_report_id,
    corrects_report_id, electricity_reading_kwh, water_reading_m3, keys_count, remotes_count, notes)
  values (p_home, original.kind, actor, original.compared_report_id, original.id,
    original.electricity_reading_kwh, original.water_reading_m3, original.keys_count,
    original.remotes_count, original.notes)
  returning id into result;
  for v_item in
    select * from public.inspection_items where report_id = original.id order by sort_order, id
  loop
    insert into public.inspection_items(home_id, report_id, room_id, room_name, asset_id, asset_name,
      condition, notes, sort_order, updated_by)
    values (p_home, result, v_item.room_id, v_item.room_name, v_item.asset_id, v_item.asset_name,
      v_item.condition, v_item.notes, v_item.sort_order, actor)
    returning id into v_new_item;
    insert into public.inspection_media(home_id, report_id, item_id, document_id, client_media_id,
      device_captured_at, server_received_at, verified_sha256, created_by)
    select p_home, result, v_new_item, m.document_id, gen_random_uuid(), m.device_captured_at,
      m.server_received_at, m.verified_sha256, actor
    from public.inspection_media m where m.item_id = v_item.id;
  end loop;
  update public.inspection_reports
    set expected_media_count = (select count(*) from public.inspection_media where report_id = result)
  where id = result;
  insert into private.operation_receipts
    values (actor, 'start_inspection_correction', p_key, request, result, now());
  perform private.audit('inspection_correction_started', p_home, result);
  return result;
end $$;

-- Replaces 7a's version: each item now lists its photos and their scan state.
create or replace function public.get_inspection_report(p_home uuid, p_report uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  r public.inspection_reports;
  v_role text := private.home_role(p_home);
  v_actor uuid := private.current_actor();
begin
  if v_role is null or v_role not in ('OWNER','ADMIN','MEMBER')
     or not private.can_read_inspection(p_home, p_report) then
    return null;
  end if;
  select * into r from public.inspection_reports where id = p_report and home_id = p_home;
  return jsonb_build_object(
    'id', r.id, 'kind', r.kind, 'state', r.state,
    'created_at', r.created_at, 'server_finalized_at', r.server_finalized_at,
    'created_by_me', coalesce(r.creator_id = v_actor, false),
    'corrects_report_id', r.corrects_report_id,
    'compared_report_id', case when r.compared_report_id is not null
      and private.can_read_inspection(p_home, r.compared_report_id) then r.compared_report_id end,
    'electricity_reading_kwh', r.electricity_reading_kwh::text,
    'water_reading_m3', r.water_reading_m3::text,
    'keys_count', r.keys_count,
    'remotes_count', r.remotes_count,
    'notes', r.notes,
    'revision', r.revision,
    'expected_media_count', r.expected_media_count,
    'can_edit', r.state = 'draft'
      and (v_role in ('OWNER','ADMIN') or coalesce(r.creator_id = v_actor, false)),
    'can_correct', r.state = 'finalized' and v_role in ('OWNER','ADMIN'),
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'id', i.id, 'room_id', i.room_id, 'room_name', i.room_name,
        'asset_id', i.asset_id, 'asset_name', i.asset_name,
        'condition', i.condition, 'notes', i.notes, 'revision', i.revision,
        'media', coalesce((select jsonb_agg(jsonb_build_object(
            'id', m.id, 'document_id', m.document_id,
            'client_media_id', m.client_media_id,
            'server_received_at', m.server_received_at,
            'state', d.state,
            -- A photo attached by someone else may not be readable by this
            -- user: its existence is shown, its title is not.
            'readable', coalesce(private.can_read_document(m.document_id), false),
            'title', case when coalesce(private.can_read_document(m.document_id), false)
              then d.title end)
          order by m.server_received_at, m.id)
          from public.inspection_media m join public.documents d on d.id = m.document_id
          where m.item_id = i.id), '[]'::jsonb))
      order by i.sort_order, i.id)
      from public.inspection_items i where i.report_id = r.id and i.home_id = p_home), '[]'::jsonb));
end $$;

-- Replaces 4b's version: a document that is evidence in an inspection report is
-- not deleted from under it. Remove the photo from a draft first; a finalized
-- report keeps its photos for as long as the home exists.
create or replace function public.delete_document(p_home uuid,p_document uuid,p_revision bigint) returns void
language plpgsql security definer set search_path='' as $$
declare d public.documents;
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN']);
  select * into d from public.documents where id=p_document and home_id=p_home for update;
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  if d.state='deleting' then return; end if;
  if exists(select 1 from public.inspection_media m where m.document_id = d.id) then
    raise exception using errcode='22023', message='document_in_inspection';
  end if;
  if p_revision is distinct from d.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  perform private.queue_document_purge(d.id);
  perform private.audit('document_deletion_requested',p_home,d.id);
end $$;
commit;
