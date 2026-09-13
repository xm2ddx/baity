-- Phase 7a: inspection reports (move-in, move-out, periodic) and their checklist.
--
-- Rules from INSPECTIONS.md and DATABASE.md that the schema enforces:
--   * starting a draft snapshots the home's rooms, so a room cannot silently
--     vanish from the checklist; a room added later is added explicitly;
--   * an item starts as not_inspected, never as good;
--   * once finalized, a report and its items do not change. A mistake is fixed
--     by a correction: a new report pointing at the original;
--   * a comparison only points at a finalized report of the same home.
--
-- Photos (inspection_media) and exports are later slices. Until photos exist,
-- expected_media_count stays 0 and finalization checks that it is.
begin;

create table public.inspection_reports (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  kind text not null check (kind in ('move_in','move_out','periodic')),
  creator_id uuid references public.profiles(id) on delete set null,
  state text not null default 'draft' check (state in ('draft','uploading','finalized')),
  expected_media_count integer not null default 0 check (expected_media_count between 0 and 500),
  -- Units are part of the column name, so a reading can never be read in the wrong unit.
  electricity_reading_kwh numeric(12,3) check (electricity_reading_kwh >= 0),
  water_reading_m3 numeric(12,3) check (water_reading_m3 >= 0),
  keys_count integer check (keys_count between 0 and 1000),
  remotes_count integer check (remotes_count between 0 and 1000),
  notes text check (notes is null or char_length(notes) between 1 and 4000),
  corrects_report_id uuid,
  compared_report_id uuid,
  revision bigint not null default 1 check (revision > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- The server's clock, not the phone's. It proves when the report was closed,
  -- not when anything in it happened.
  server_finalized_at timestamptz,
  unique (home_id, id),
  foreign key (home_id, corrects_report_id) references public.inspection_reports(home_id, id),
  foreign key (home_id, compared_report_id)
    references public.inspection_reports(home_id, id) on delete set null (compared_report_id),
  check ((state = 'finalized') = (server_finalized_at is not null)),
  check (corrects_report_id is null or corrects_report_id <> id),
  check (compared_report_id is null or compared_report_id <> id)
);
create index inspection_reports_home_idx on public.inspection_reports(home_id, created_at desc, id);

create table public.inspection_items (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  report_id uuid not null,
  -- The names are copied when the item is created. Deleting the room or the
  -- appliance later clears only the link; the report still says what was inspected.
  room_id uuid,
  room_name text not null check (char_length(btrim(room_name)) between 1 and 60),
  asset_id uuid,
  asset_name text check (asset_name is null or char_length(btrim(asset_name)) between 1 and 80),
  condition text not null default 'not_inspected'
    check (condition in ('good','minor_damage','major_damage','not_inspected')),
  notes text check (notes is null or char_length(notes) between 1 and 2000),
  sort_order integer not null default 0 check (sort_order between 0 and 10000),
  revision bigint not null default 1 check (revision > 0),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  unique (home_id, report_id, id),
  foreign key (home_id, report_id) references public.inspection_reports(home_id, id) on delete cascade,
  foreign key (home_id, room_id) references public.rooms(home_id, id) on delete set null (room_id),
  foreign key (home_id, asset_id) references public.assets(home_id, id) on delete set null (asset_id),
  check (asset_id is null or asset_name is not null)
);
create index inspection_items_report_idx on public.inspection_items(home_id, report_id, sort_order, id);
create unique index inspection_items_room_asset_unique on public.inspection_items(
  report_id, room_id, coalesce(asset_id, '00000000-0000-0000-0000-000000000000'::uuid))
  where room_id is not null;

alter table public.inspection_reports enable row level security;
alter table public.inspection_items enable row level security;
revoke all on public.inspection_reports, public.inspection_items from public, anon, authenticated;

/*
 * Defence in depth under the commands: a finalized report and its items reject
 * any change, whoever the writer is. The only changes accepted are the ones a
 * foreign key makes on its own — clearing a link to a deleted room, appliance,
 * profile or compared report — and removal when the home itself is deleted.
 */
create function private.guard_finalized_inspection_report() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if old.state <> 'finalized' then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if not exists(select 1 from public.homes h where h.id = old.home_id and h.lifecycle = 'active') then
      return old;
    end if;
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  if (new.id, new.home_id, new.kind, new.state, new.expected_media_count,
      new.electricity_reading_kwh, new.water_reading_m3, new.keys_count, new.remotes_count,
      new.notes, new.corrects_report_id, new.revision, new.created_at, new.updated_at,
      new.server_finalized_at)
     is distinct from
     (old.id, old.home_id, old.kind, old.state, old.expected_media_count,
      old.electricity_reading_kwh, old.water_reading_m3, old.keys_count, old.remotes_count,
      old.notes, old.corrects_report_id, old.revision, old.created_at, old.updated_at,
      old.server_finalized_at)
     or (new.creator_id is distinct from old.creator_id and new.creator_id is not null)
     or (new.compared_report_id is distinct from old.compared_report_id and new.compared_report_id is not null)
  then
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  return new;
end $$;
revoke all on function private.guard_finalized_inspection_report() from public, anon, authenticated;
create trigger inspection_reports_finalized_guard before update or delete on public.inspection_reports
  for each row execute function private.guard_finalized_inspection_report();

create function private.guard_finalized_inspection_item() returns trigger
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
  if (new.id, new.home_id, new.report_id, new.room_name, new.asset_name, new.condition,
      new.notes, new.sort_order, new.revision, new.updated_at)
     is distinct from
     (old.id, old.home_id, old.report_id, old.room_name, old.asset_name, old.condition,
      old.notes, old.sort_order, old.revision, old.updated_at)
     or (new.room_id is distinct from old.room_id and new.room_id is not null)
     or (new.asset_id is distinct from old.asset_id and new.asset_id is not null)
     or (new.updated_by is distinct from old.updated_by and new.updated_by is not null)
  then
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  return new;
end $$;
revoke all on function private.guard_finalized_inspection_item() from public, anon, authenticated;
create trigger inspection_items_finalized_guard before insert or update or delete on public.inspection_items
  for each row execute function private.guard_finalized_inspection_item();

/*
 * A reading arrives as decimal text for the same reason money does: a JSON
 * number is a double, and a meter reading that drifts is not evidence. Arabic
 * digits are normalised by the app; the server accepts ASCII only.
 */
create function private.parse_reading(p_value text) returns numeric
language plpgsql immutable set search_path='' as $$
begin
  if p_value is null or btrim(p_value) = '' then return null; end if;
  if btrim(p_value) !~ '^[0-9]{1,9}([.][0-9]{1,3})?$' then
    raise exception using errcode='22023', message='invalid_reading';
  end if;
  return btrim(p_value)::numeric;
end $$;
revoke all on function private.parse_reading(text) from public, anon, authenticated;

-- OWNER/ADMIN read every report; a MEMBER reads the reports they created.
create function private.can_read_inspection(p_home uuid, p_report uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.inspection_reports r
    where r.id = p_report and r.home_id = p_home
      and (private.home_role(p_home) in ('OWNER','ADMIN')
        or (private.home_role(p_home) = 'MEMBER' and r.creator_id = private.current_actor())))
$$;
revoke all on function private.can_read_inspection(uuid, uuid) from public, anon, authenticated;

/*
 * Locks the home and a draft the caller may edit. p_revision is checked when
 * given; item commands pass null because each item carries its own revision.
 */
create function private.lock_inspection_draft(p_home uuid, p_report uuid, p_revision bigint)
returns public.inspection_reports
language plpgsql security definer set search_path='' as $$
declare r public.inspection_reports; v_role text;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  v_role := private.home_role(p_home);
  select * into r from public.inspection_reports
    where id = p_report and home_id = p_home for update;
  if not found or not (v_role in ('OWNER','ADMIN') or r.creator_id = private.current_actor()) then
    raise exception using errcode='42501', message='not_found';
  end if;
  if r.state <> 'draft' then
    raise exception using errcode='22023', message='inspection_finalized';
  end if;
  if p_revision is not null and p_revision is distinct from r.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  return r;
end $$;
revoke all on function private.lock_inspection_draft(uuid, uuid, bigint) from public, anon, authenticated;

create function public.start_inspection(p_home uuid, p_kind text, p_compared_report uuid, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  request bytea;
  receipt private.operation_receipts;
  compared public.inspection_reports;
  result uuid;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_kind is null or p_kind not in ('move_in','move_out','periodic') then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_kind, p_compared_report)::text, 'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'start_inspection' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  if p_compared_report is not null then
    select * into compared from public.inspection_reports
      where id = p_compared_report and home_id = p_home;
    if not found or not private.can_read_inspection(p_home, p_compared_report) then
      raise exception using errcode='42501', message='not_found';
    end if;
    if compared.state <> 'finalized' then
      raise exception using errcode='22023', message='compared_not_finalized';
    end if;
  end if;
  if (select count(*) from public.inspection_reports
      where home_id = p_home and state <> 'finalized') >= 20 then
    raise exception using errcode='22023', message='draft_limit';
  end if;
  insert into public.inspection_reports(home_id, kind, creator_id, compared_report_id)
  values (p_home, p_kind, actor, p_compared_report)
  returning id into result;
  -- The checklist is every room as it is now, in the home's own order.
  insert into public.inspection_items(home_id, report_id, room_id, room_name, sort_order, updated_by)
  select p_home, result, r.id, btrim(r.name),
    least((row_number() over (order by r.sort_order, r.name, r.id)) * 10, 10000)::int, actor
  from public.rooms r where r.home_id = p_home;
  insert into private.operation_receipts values (actor, 'start_inspection', p_key, request, result, now());
  perform private.audit('inspection_started', p_home, result);
  return result;
end $$;

create function public.update_inspection_report(p_home uuid, p_report uuid,
  p_electricity text, p_water text, p_keys int, p_remotes int, p_notes text, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare
  r public.inspection_reports;
  v_electricity numeric;
  v_water numeric;
  v_notes text := nullif(btrim(p_notes), '');
begin
  if p_revision is null then raise exception using errcode='22023', message='invalid_input'; end if;
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  select * into r from public.inspection_reports where id = p_report and home_id = p_home;
  if found and r.state = 'draft'
     and (r.electricity_reading_kwh, r.water_reading_m3, r.keys_count, r.remotes_count, r.notes)
       is not distinct from (private.parse_reading(p_electricity), private.parse_reading(p_water),
         p_keys, p_remotes, v_notes)
     and p_revision in (r.revision, r.revision - 1)
     and private.can_read_inspection(p_home, p_report)
  then
    -- Nothing to change, or a retry of an update that already landed.
    return r.revision;
  end if;
  r := private.lock_inspection_draft(p_home, p_report, p_revision);
  v_electricity := private.parse_reading(p_electricity);
  v_water := private.parse_reading(p_water);
  if p_keys < 0 or p_keys > 1000 or p_remotes < 0 or p_remotes > 1000
     or char_length(v_notes) > 4000 then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  update public.inspection_reports set electricity_reading_kwh = v_electricity,
    water_reading_m3 = v_water, keys_count = p_keys, remotes_count = p_remotes, notes = v_notes,
    revision = revision + 1, updated_at = now()
  where id = p_report;
  return r.revision + 1;
end $$;

create function public.add_inspection_item(p_home uuid, p_report uuid, p_room uuid, p_asset uuid, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  request bytea;
  receipt private.operation_receipts;
  v_room public.rooms;
  v_asset public.assets;
  result uuid;
begin
  perform private.lock_inspection_draft(p_home, p_report, null);
  actor := private.current_actor();
  if p_key is null or p_room is null then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_report, p_room, p_asset)::text, 'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'add_inspection_item' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  select * into v_room from public.rooms where id = p_room and home_id = p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_asset is not null then
    select * into v_asset from public.assets
      where id = p_asset and home_id = p_home and lifecycle = 'active';
    if not found then raise exception using errcode='42501', message='not_found'; end if;
  end if;
  if exists(select 1 from public.inspection_items
      where report_id = p_report and room_id = p_room and asset_id is not distinct from p_asset) then
    raise exception using errcode='22023', message='item_exists';
  end if;
  if (select count(*) from public.inspection_items where report_id = p_report) >= 300 then
    raise exception using errcode='22023', message='item_limit';
  end if;
  insert into public.inspection_items(home_id, report_id, room_id, room_name, asset_id, asset_name,
    sort_order, updated_by)
  values (p_home, p_report, p_room, btrim(v_room.name), p_asset, btrim(v_asset.name),
    least(coalesce((select max(sort_order) from public.inspection_items where report_id = p_report), 0) + 10, 10000),
    actor)
  returning id into result;
  insert into private.operation_receipts values (actor, 'add_inspection_item', p_key, request, result, now());
  return result;
end $$;

create function public.update_inspection_item(p_home uuid, p_report uuid, p_item uuid,
  p_condition text, p_notes text, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare
  item public.inspection_items;
  v_notes text := nullif(btrim(p_notes), '');
begin
  perform private.lock_inspection_draft(p_home, p_report, null);
  if p_condition is null or p_condition not in ('good','minor_damage','major_damage','not_inspected')
     or char_length(v_notes) > 2000 then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  select * into item from public.inspection_items
    where id = p_item and report_id = p_report and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if (item.condition, item.notes) is not distinct from (p_condition, v_notes)
     and p_revision in (item.revision, item.revision - 1) then
    return item.revision;
  end if;
  if p_revision is distinct from item.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  update public.inspection_items set condition = p_condition, notes = v_notes,
    revision = revision + 1, updated_by = private.current_actor(), updated_at = now()
  where id = p_item;
  return item.revision + 1;
end $$;

/*
 * Closes the report. Returns the server time it was closed. A retry of a
 * finalisation that already landed carries the revision it was based on and
 * gets the same answer instead of an error.
 */
create function public.finalize_inspection(p_home uuid, p_report uuid, p_revision bigint)
returns timestamptz language plpgsql security definer set search_path='' as $$
declare r public.inspection_reports; v_role text; v_at timestamptz;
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
  -- Photos arrive in a later slice; until then a report cannot expect any.
  if r.expected_media_count <> 0 then
    raise exception using errcode='22023', message='media_pending';
  end if;
  v_at := now();
  update public.inspection_reports set state = 'finalized', server_finalized_at = v_at,
    revision = revision + 1, updated_at = v_at
  where id = p_report;
  perform private.audit('inspection_finalized', p_home, p_report);
  return v_at;
end $$;

-- A finalized report is never edited. Owners and admins open a correction: a
-- new draft that starts from the original's content and points back to it.
create function public.start_inspection_correction(p_home uuid, p_report uuid, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  request bytea;
  receipt private.operation_receipts;
  original public.inspection_reports;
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
  insert into public.inspection_items(home_id, report_id, room_id, room_name, asset_id, asset_name,
    condition, notes, sort_order, updated_by)
  select p_home, result, i.room_id, i.room_name, i.asset_id, i.asset_name, i.condition, i.notes,
    i.sort_order, actor
  from public.inspection_items i where i.report_id = original.id;
  insert into private.operation_receipts
    values (actor, 'start_inspection_correction', p_key, request, result, now());
  perform private.audit('inspection_correction_started', p_home, result);
  return result;
end $$;

create function public.delete_inspection_draft(p_home uuid, p_report uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
begin
  if p_revision is null then raise exception using errcode='22023', message='invalid_input'; end if;
  perform private.lock_inspection_draft(p_home, p_report, p_revision);
  delete from public.inspection_reports where id = p_report;
  perform private.audit('inspection_draft_deleted', p_home, p_report);
end $$;

-- One JSON value, not table rows: the API caps rows per response, and a list
-- cut short without saying so would look complete.
create function public.list_inspection_reports(p_home uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_role text := private.home_role(p_home); v_actor uuid := private.current_actor();
begin
  if v_role is null or v_role not in ('OWNER','ADMIN','MEMBER') then return null; end if;
  return coalesce((
    select jsonb_agg(listed.entry order by listed.created_at desc, listed.id)
    from (
      select r.created_at, r.id, jsonb_build_object(
        'id', r.id, 'kind', r.kind, 'state', r.state, 'created_at', r.created_at,
        'server_finalized_at', r.server_finalized_at,
        'corrects_report_id', r.corrects_report_id,
        'created_by_me', coalesce(r.creator_id = v_actor, false),
        'items', (select count(*) from public.inspection_items i where i.report_id = r.id),
        'not_inspected', (select count(*) from public.inspection_items i
          where i.report_id = r.id and i.condition = 'not_inspected'),
        'damaged', (select count(*) from public.inspection_items i
          where i.report_id = r.id and i.condition in ('minor_damage','major_damage'))) as entry
      from public.inspection_reports r
      where r.home_id = p_home and (v_role in ('OWNER','ADMIN') or r.creator_id = v_actor)
      order by r.created_at desc, r.id
      limit 200
    ) as listed), '[]'::jsonb);
end $$;

create function public.get_inspection_report(p_home uuid, p_report uuid) returns jsonb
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
    -- A member is not told about a report they may not read.
    'compared_report_id', case when r.compared_report_id is not null
      and private.can_read_inspection(p_home, r.compared_report_id) then r.compared_report_id end,
    'electricity_reading_kwh', r.electricity_reading_kwh::text,
    'water_reading_m3', r.water_reading_m3::text,
    'keys_count', r.keys_count,
    'remotes_count', r.remotes_count,
    'notes', r.notes,
    'revision', r.revision,
    'can_edit', r.state = 'draft'
      and (v_role in ('OWNER','ADMIN') or coalesce(r.creator_id = v_actor, false)),
    'can_correct', r.state = 'finalized' and v_role in ('OWNER','ADMIN'),
    'items', coalesce((select jsonb_agg(jsonb_build_object(
        'id', i.id, 'room_id', i.room_id, 'room_name', i.room_name,
        'asset_id', i.asset_id, 'asset_name', i.asset_name,
        'condition', i.condition, 'notes', i.notes, 'revision', i.revision)
      order by i.sort_order, i.id)
      from public.inspection_items i where i.report_id = r.id and i.home_id = p_home), '[]'::jsonb));
end $$;

revoke all on function
  public.start_inspection(uuid,text,uuid,uuid),
  public.update_inspection_report(uuid,uuid,text,text,int,int,text,bigint),
  public.add_inspection_item(uuid,uuid,uuid,uuid,uuid),
  public.update_inspection_item(uuid,uuid,uuid,text,text,bigint),
  public.finalize_inspection(uuid,uuid,bigint),
  public.start_inspection_correction(uuid,uuid,uuid),
  public.delete_inspection_draft(uuid,uuid,bigint),
  public.list_inspection_reports(uuid),
  public.get_inspection_report(uuid,uuid) from public, anon;
grant execute on function
  public.start_inspection(uuid,text,uuid,uuid),
  public.update_inspection_report(uuid,uuid,text,text,int,int,text,bigint),
  public.add_inspection_item(uuid,uuid,uuid,uuid,uuid),
  public.update_inspection_item(uuid,uuid,uuid,text,text,bigint),
  public.finalize_inspection(uuid,uuid,bigint),
  public.start_inspection_correction(uuid,uuid,uuid),
  public.delete_inspection_draft(uuid,uuid,bigint),
  public.list_inspection_reports(uuid),
  public.get_inspection_report(uuid,uuid) to authenticated;
commit;
