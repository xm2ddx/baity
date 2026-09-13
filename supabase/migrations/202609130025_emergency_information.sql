-- Phase 6f: what a household needs to find in a power cut, a leak or a fire.
--
-- Design rules (DATABASE.md, AUTHORIZATION.md, PRIVACY.md):
--   * locations are descriptions ("behind the kitchen door"), never coordinates;
--   * contacts are typed rows the user typed in, never synced from the phone;
--   * OWNER/ADMIN manage, MEMBER reads and updates, VIEWER sees nothing;
--   * no client table rights at all: reads and writes go through the commands.
begin;

/*
 * A list of short, trimmed, distinct descriptions. Used by CHECK constraints,
 * so the rule holds for any writer, not only for the commands below.
 */
create function private.valid_location_list(p_items text[], p_max int) returns boolean
language sql immutable set search_path='' as $$
  select p_items is not null
    and cardinality(p_items) <= p_max
    and not exists (select 1 from unnest(p_items) as item
      where item is null or item <> btrim(item) or char_length(item) not between 1 and 120)
    and cardinality(p_items) = (select count(distinct item) from unnest(p_items) as item)
$$;
revoke all on function private.valid_location_list(text[], int) from public, anon, authenticated;

/*
 * Arabic-Indic and Persian digits become ASCII, and spaces, dashes, dots and
 * brackets are treated as formatting. Nothing else is rewritten: a number is
 * stored as the user meant it, never "corrected" into a guess (§5).
 */
create function private.normalize_phone(p_phone text) returns text
language plpgsql immutable set search_path='' as $$
declare v text;
begin
  v := translate(btrim(coalesce(p_phone, '')),
    '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹ -().', '01234567890123456789');
  if v !~ '^[+]?[0-9]{3,15}$' then
    raise exception using errcode='22023', message='invalid_phone';
  end if;
  return v;
end $$;
revoke all on function private.normalize_phone(text) from public, anon, authenticated;

create table public.emergency_information (
  home_id uuid primary key references public.homes(id) on delete cascade,
  main_breaker_location text
    check (main_breaker_location is null or char_length(main_breaker_location) between 1 and 300),
  water_shutoff_location text
    check (water_shutoff_location is null or char_length(water_shutoff_location) between 1 and 300),
  extinguisher_locations text[] not null default '{}'
    check (private.valid_location_list(extinguisher_locations, 10)),
  smoke_alarm_locations text[] not null default '{}'
    check (private.valid_location_list(smoke_alarm_locations, 20)),
  instructions text check (instructions is null or char_length(instructions) between 1 and 2000),
  insurance_document_id uuid,
  revision bigint not null default 1 check (revision > 0),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  -- The policy document must belong to the same home. Purging that document
  -- clears only the link, never the rest of the emergency record.
  foreign key (home_id, insurance_document_id)
    references public.documents(home_id, id) on delete set null (insurance_document_id)
);

create table public.emergency_contacts (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80 and name = btrim(name)),
  phone text not null check (phone ~ '^[+]?[0-9]{3,15}$'),
  kind text not null check (kind in ('emergency_service','family','neighbor','landlord',
    'building_management','utility','technician','other')),
  sort_order smallint not null default 0 check (sort_order between 0 and 99),
  revision bigint not null default 1 check (revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (home_id, id)
);
create index emergency_contacts_home_idx on public.emergency_contacts(home_id, sort_order, id);

alter table public.emergency_information enable row level security;
alter table public.emergency_contacts enable row level security;
revoke all on public.emergency_information, public.emergency_contacts from public, anon, authenticated;

/*
 * One read for the whole screen. A viewer or a stranger gets null, not an
 * error, so the response does not confirm the home exists.
 *
 * An insurance document the caller may not open is reported as restricted
 * rather than absent: "no policy on file" would be a false negative (§43).
 */
create function public.get_home_emergency(p_home uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  v_role text := private.home_role(p_home);
  info public.emergency_information;
  v_readable boolean := false;
  v_live boolean := false;
begin
  if v_role is null or v_role not in ('OWNER','ADMIN','MEMBER') then return null; end if;
  select * into info from public.emergency_information where home_id = p_home;
  if info.insurance_document_id is not null then
    v_live := exists(select 1 from public.documents
      where id = info.insurance_document_id and state <> 'deleting');
    v_readable := v_live and coalesce(private.can_read_document(info.insurance_document_id), false);
  end if;
  return jsonb_build_object(
    'information', case when info.home_id is null then null else jsonb_build_object(
      'main_breaker_location', info.main_breaker_location,
      'water_shutoff_location', info.water_shutoff_location,
      'extinguisher_locations', to_jsonb(info.extinguisher_locations),
      'smoke_alarm_locations', to_jsonb(info.smoke_alarm_locations),
      'instructions', info.instructions,
      'insurance_document_id', case when v_readable then info.insurance_document_id end,
      'insurance_document_restricted', v_live and not v_readable,
      'revision', info.revision,
      'updated_at', info.updated_at) end,
    'contacts', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'phone', c.phone, 'kind', c.kind,
        'sort_order', c.sort_order, 'revision', c.revision)
      order by c.sort_order, c.name, c.id)
      from public.emergency_contacts c where c.home_id = p_home), '[]'::jsonb),
    'can_manage_contacts', v_role in ('OWNER','ADMIN'));
end $$;

/*
 * Saves the whole record. p_revision is 0 when nothing is stored yet.
 * Returns the stored revision.
 */
create function public.save_emergency_information(p_home uuid, p_main_breaker text,
  p_water_shutoff text, p_extinguishers text[], p_smoke_alarms text[], p_instructions text,
  p_insurance_document uuid, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  current public.emergency_information;
  v_breaker text := nullif(btrim(p_main_breaker), '');
  v_water text := nullif(btrim(p_water_shutoff), '');
  v_instructions text := nullif(btrim(p_instructions), '');
  v_ext text[];
  v_smoke text[];
  v_doc uuid;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  select coalesce(array_agg(btrim(x) order by ord), '{}') into v_ext
    from unnest(coalesce(p_extinguishers, '{}')) with ordinality as t(x, ord)
    where nullif(btrim(x), '') is not null;
  select coalesce(array_agg(btrim(x) order by ord), '{}') into v_smoke
    from unnest(coalesce(p_smoke_alarms, '{}')) with ordinality as t(x, ord)
    where nullif(btrim(x), '') is not null;
  if char_length(v_breaker) > 300 or char_length(v_water) > 300
     or char_length(v_instructions) > 2000
     or not private.valid_location_list(v_ext, 10)
     or not private.valid_location_list(v_smoke, 20)
  then raise exception using errcode='22023', message='invalid_input'; end if;

  select * into current from public.emergency_information where home_id = p_home for update;

  -- A member cannot see the owner's policy document, so the form they submit
  -- carries no link. Treating that as "remove it" would silently drop the
  -- owner's evidence; a link the caller cannot see is not theirs to change.
  if current.insurance_document_id is not null
     and exists(select 1 from public.documents
       where id = current.insurance_document_id and state <> 'deleting')
     and not coalesce(private.can_read_document(current.insurance_document_id), false)
  then
    v_doc := current.insurance_document_id;
  else
    v_doc := p_insurance_document;
    if v_doc is not null and (
      not exists(select 1 from public.documents d
        where d.id = v_doc and d.home_id = p_home and d.state <> 'deleting')
      or not coalesce(private.can_read_document(v_doc), false))
    then raise exception using errcode='42501', message='not_found'; end if;
  end if;

  if current.home_id is null then
    if coalesce(p_revision, 0) <> 0 then
      raise exception using errcode='40001', message='revision_conflict';
    end if;
    insert into public.emergency_information(home_id, main_breaker_location,
      water_shutoff_location, extinguisher_locations, smoke_alarm_locations, instructions,
      insurance_document_id, updated_by)
    values (p_home, v_breaker, v_water, v_ext, v_smoke, v_instructions, v_doc, actor);
    perform private.audit('emergency_information_saved', p_home, p_home);
    return 1;
  end if;

  if (current.main_breaker_location, current.water_shutoff_location,
      current.extinguisher_locations, current.smoke_alarm_locations, current.instructions,
      current.insurance_document_id)
     is not distinct from (v_breaker, v_water, v_ext, v_smoke, v_instructions, v_doc)
  then
    -- Nothing to change. This is also how a retry of a save that already
    -- landed (so it carries the previous revision) learns it succeeded,
    -- instead of being told someone else changed the record.
    if p_revision = current.revision
       or (p_revision = current.revision - 1 and current.updated_by is not distinct from actor)
    then return current.revision; end if;
  end if;
  if p_revision is distinct from current.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;

  update public.emergency_information set main_breaker_location = v_breaker,
    water_shutoff_location = v_water, extinguisher_locations = v_ext,
    smoke_alarm_locations = v_smoke, instructions = v_instructions,
    insurance_document_id = v_doc, revision = revision + 1, updated_by = actor,
    updated_at = now()
  where home_id = p_home;
  perform private.audit('emergency_information_saved', p_home, p_home);
  return current.revision + 1;
end $$;

/*
 * Adds a contact (OWNER/ADMIN, idempotency key) or edits one (OWNER/ADMIN/MEMBER,
 * revision). A home keeps at most 20: a list longer than that is not something
 * anyone reads in an emergency.
 */
create function public.save_emergency_contact(p_home uuid, p_contact uuid, p_name text,
  p_phone text, p_kind text, p_sort_order int, p_revision bigint, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  actor uuid;
  v_role text;
  v_name text := btrim(p_name);
  v_phone text;
  request bytea;
  receipt private.operation_receipts;
  result uuid;
  current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  v_role := private.home_role(p_home);
  if v_name is null or char_length(v_name) not between 1 and 80
     or p_kind is null or p_kind not in ('emergency_service','family','neighbor','landlord',
       'building_management','utility','technician','other')
     or p_sort_order is null or p_sort_order not between 0 and 99
  then raise exception using errcode='22023', message='invalid_input'; end if;
  v_phone := private.normalize_phone(p_phone);

  if p_contact is null then
    if v_role not in ('OWNER','ADMIN') then
      raise exception using errcode='42501', message='not_found';
    end if;
    if p_key is null then raise exception using errcode='22023', message='invalid_input'; end if;
    request := sha256(convert_to(
      jsonb_build_array(p_home, v_name, v_phone, p_kind, p_sort_order)::text, 'UTF8'));
    select * into receipt from private.operation_receipts
      where actor_id = actor and operation = 'save_emergency_contact' and key = p_key;
    if found then
      if receipt.request_hash <> request then
        raise exception using errcode='22023', message='idempotency_conflict';
      end if;
      return receipt.result_id;
    end if;
    if (select count(*) from public.emergency_contacts where home_id = p_home) >= 20 then
      raise exception using errcode='22023', message='contact_limit';
    end if;
    insert into public.emergency_contacts(home_id, name, phone, kind, sort_order, created_by)
    values (p_home, v_name, v_phone, p_kind, p_sort_order, actor)
    returning id into result;
    insert into private.operation_receipts
      values (actor, 'save_emergency_contact', p_key, request, result, now());
    perform private.audit('emergency_contact_added', p_home, result);
    return result;
  end if;

  select revision into current from public.emergency_contacts
    where id = p_contact and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  update public.emergency_contacts set name = v_name, phone = v_phone, kind = p_kind,
    sort_order = p_sort_order, revision = revision + 1, updated_at = now()
  where id = p_contact;
  perform private.audit('emergency_contact_updated', p_home, p_contact);
  return p_contact;
end $$;

create function public.delete_emergency_contact(p_home uuid, p_contact uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  select revision into current from public.emergency_contacts
    where id = p_contact and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  delete from public.emergency_contacts where id = p_contact;
  perform private.audit('emergency_contact_deleted', p_home, p_contact);
end $$;

revoke all on function
  public.get_home_emergency(uuid),
  public.save_emergency_information(uuid,text,text,text[],text[],text,uuid,bigint),
  public.save_emergency_contact(uuid,uuid,text,text,text,int,bigint,uuid),
  public.delete_emergency_contact(uuid,uuid,bigint) from public, anon;
grant execute on function
  public.get_home_emergency(uuid),
  public.save_emergency_information(uuid,text,text,text[],text[],text,uuid,bigint),
  public.save_emergency_contact(uuid,uuid,text,text,text,int,bigint,uuid),
  public.delete_emergency_contact(uuid,uuid,bigint) to authenticated;
commit;
