-- Phase 3 commands. The client never writes a table; it calls one of these.
-- Each mutation takes the home lock first (which also proves the role and that
-- the home is still active), then checks the expected revision, then writes.
begin;

create function public.list_asset_categories()
returns table(code text, label_key text, template_version integer, allowed_keys jsonb)
language sql stable security definer set search_path='' as $$
  select c.code, c.label_key, c.template_version, c.metadata_schema->'allowed_keys'
  from public.asset_categories c
  where c.is_active and private.current_actor() is not null
  order by c.sort_order, c.code
$$;

create function public.list_feature_flags()
returns table(key text, enabled boolean)
language sql stable security definer set search_path='' as $$
  select f.key, f.enabled from public.feature_flags f
  where private.current_actor() is not null
  order by f.key
$$;

create function public.list_rooms(p_home uuid)
returns table(id uuid, name text, floor_label text, sort_order integer, revision bigint, asset_count bigint)
language sql stable security definer set search_path='' as $$
  select r.id, r.name, r.floor_label, r.sort_order, r.revision,
    (select count(*) from public.assets a where a.room_id = r.id and a.lifecycle <> 'retired')
  from public.rooms r
  where r.home_id = p_home and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by r.sort_order, r.name, r.id
  limit 200
$$;

create function public.create_room(p_home uuid, p_name text, p_floor text, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_name is null then raise exception using errcode='22023', message='invalid_input'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, btrim(p_name), btrim(p_floor))::text,'UTF8'));
  select result_id into result from private.operation_receipts
    where actor_id=actor and operation='create_room' and key=p_key and request_hash=request;
  if found then return result; end if;
  if exists(select 1 from private.operation_receipts where actor_id=actor and operation='create_room' and key=p_key)
  then raise exception using errcode='22023', message='idempotency_conflict'; end if;
  if (select count(*) from public.rooms where home_id=p_home) >= 200
  then raise exception using errcode='22023', message='room_limit'; end if;
  insert into public.rooms(home_id, name, floor_label, created_by)
  values (p_home, btrim(p_name), nullif(btrim(p_floor),''), actor) returning id into result;
  insert into private.operation_receipts values(actor,'create_room',p_key,request,result,now());
  perform private.audit('room_created', p_home, result);
  return result;
end $$;

create function public.update_room(p_home uuid, p_room uuid, p_name text, p_floor text,
  p_sort integer, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  select revision into current from public.rooms where id=p_room and home_id=p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then raise exception using errcode='40001', message='revision_conflict'; end if;
  update public.rooms set
    name = coalesce(nullif(btrim(p_name),''), name),
    floor_label = case when p_floor is null then floor_label else nullif(btrim(p_floor),'') end,
    sort_order = coalesce(p_sort, sort_order),
    revision = revision + 1, updated_at = now()
  where id=p_room returning revision into current;
  perform private.audit('room_updated', p_home, p_room);
  return current;
end $$;

-- Deleting a room must never delete the appliances recorded in it. The foreign
-- key restricts, and the command turns that into an explicit conflict so the UI
-- can ask the user to move the assets first.
create function public.delete_room(p_home uuid, p_room uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if exists(select 1 from public.assets where home_id=p_home and room_id=p_room)
  then raise exception using errcode='23503', message='room_not_empty'; end if;
  delete from public.rooms where id=p_room and home_id=p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  perform private.audit('room_deleted', p_home, p_room);
end $$;

create function public.list_assets(p_home uuid, p_room uuid default null)
returns table(id uuid, name text, category_code text, brand text, model text, room_id uuid,
  condition text, lifecycle text, purchased_on date, revision bigint, identifier_count bigint)
language sql stable security definer set search_path='' as $$
  select a.id, a.name, a.category_code, a.brand, a.model, a.room_id, a.condition, a.lifecycle,
    a.purchased_on, a.revision,
    (select count(*) from public.asset_identifiers i where i.asset_id = a.id)
  from public.assets a
  where a.home_id = p_home
    and (p_room is null or a.room_id = p_room)
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by a.lifecycle, a.name, a.id
  limit 500
$$;

-- Identifiers and metadata travel with the asset only through this command, so
-- a role that may not read them cannot obtain them by another route.
create function public.get_asset(p_home uuid, p_asset uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object(
    'id', a.id, 'name', a.name, 'category_code', a.category_code, 'brand', a.brand,
    'model', a.model, 'room_id', a.room_id, 'condition', a.condition, 'lifecycle', a.lifecycle,
    'purchased_on', a.purchased_on, 'revision', a.revision,
    'replaced_by_id', a.replaced_by_id,
    'identifiers', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'kind', i.kind, 'value', i.value)
                                              order by i.kind, i.created_at)
                             from public.asset_identifiers i where i.asset_id = a.id), '[]'::jsonb),
    'metadata', coalesce((select jsonb_build_object('schema_version', m.schema_version, 'properties', m.properties)
                          from public.asset_metadata m where m.asset_id = a.id), '{}'::jsonb))
  from public.assets a
  where a.id = p_asset and a.home_id = p_home
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
$$;

create function public.create_asset(p_home uuid, p_room uuid, p_category text, p_name text, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_name is null or p_category is null then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  if not exists(select 1 from public.asset_categories where code=p_category and is_active)
  then raise exception using errcode='22023', message='unknown_category'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_room, p_category, btrim(p_name))::text,'UTF8'));
  select result_id into result from private.operation_receipts
    where actor_id=actor and operation='create_asset' and key=p_key and request_hash=request;
  if found then return result; end if;
  if exists(select 1 from private.operation_receipts where actor_id=actor and operation='create_asset' and key=p_key)
  then raise exception using errcode='22023', message='idempotency_conflict'; end if;
  if (select count(*) from public.assets where home_id=p_home) >= 2000
  then raise exception using errcode='22023', message='asset_limit'; end if;
  insert into public.assets(home_id, room_id, category_code, name, created_by)
  values (p_home, p_room, p_category, btrim(p_name), actor) returning id into result;
  insert into private.operation_receipts values(actor,'create_asset',p_key,request,result,now());
  perform private.audit('asset_created', p_home, result);
  return result;
end $$;

-- Explicit field allowlist: home_id, lifecycle, replacement and revision are not
-- writable here, so no caller can move an asset between homes or fake a history.
create function public.update_asset(p_home uuid, p_asset uuid, p_name text, p_brand text,
  p_model text, p_purchased_on date, p_condition text, p_room uuid, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  select revision into current from public.assets where id=p_asset and home_id=p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then raise exception using errcode='40001', message='revision_conflict'; end if;
  if p_condition is not null and p_condition not in ('good','fair','poor','unknown')
  then raise exception using errcode='22023', message='invalid_input'; end if;
  -- A purchase date in the future is a typo, not a fact we should record.
  if p_purchased_on is not null and p_purchased_on > current_date
  then raise exception using errcode='22023', message='purchase_date_in_future'; end if;
  update public.assets set
    name = coalesce(nullif(btrim(p_name),''), name),
    brand = case when p_brand is null then brand else nullif(btrim(p_brand),'') end,
    model = case when p_model is null then model else nullif(btrim(p_model),'') end,
    purchased_on = coalesce(p_purchased_on, purchased_on),
    condition = coalesce(p_condition, condition),
    room_id = case when p_room is null then room_id else p_room end,
    revision = revision + 1, updated_at = now()
  where id=p_asset returning revision into current;
  perform private.audit('asset_updated', p_home, p_asset);
  return current;
end $$;

create function public.replace_asset(p_home uuid, p_asset uuid, p_replacement uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if p_replacement is null or p_replacement = p_asset
  then raise exception using errcode='22023', message='invalid_input'; end if;
  select revision into current from public.assets where id=p_asset and home_id=p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then raise exception using errcode='40001', message='revision_conflict'; end if;
  -- The replacement must be an active asset of this same home; the composite key
  -- makes a cross-home replacement impossible, and this keeps a chain sane.
  if not exists(select 1 from public.assets where id=p_replacement and home_id=p_home and lifecycle='active')
  then raise exception using errcode='22023', message='invalid_replacement'; end if;
  update public.assets set lifecycle='replaced', replaced_by_id=p_replacement,
    revision=revision+1, updated_at=now() where id=p_asset;
  perform private.audit('asset_replaced', p_home, p_asset);
end $$;

create function public.retire_asset(p_home uuid, p_asset uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  select revision into current from public.assets where id=p_asset and home_id=p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then raise exception using errcode='40001', message='revision_conflict'; end if;
  update public.assets set lifecycle='retired', revision=revision+1, updated_at=now() where id=p_asset;
  perform private.audit('asset_retired', p_home, p_asset);
end $$;

-- Deletion removes history. A member may record and correct, but only an owner or
-- admin may erase, and an asset another asset replaced cannot vanish silently.
create function public.delete_asset(p_home uuid, p_asset uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if exists(select 1 from public.assets where home_id=p_home and replaced_by_id=p_asset)
  then raise exception using errcode='23503', message='asset_referenced'; end if;
  delete from public.assets where id=p_asset and home_id=p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  perform private.audit('asset_deleted', p_home, p_asset);
end $$;

-- Returns whether the same value already exists elsewhere in this home. That is a
-- hint for the user, not a rejection: the same serial legitimately appears in two
-- homes, and even inside one home a mistyped duplicate is theirs to resolve (§52).
create function public.add_asset_identifier(p_home uuid, p_asset uuid, p_kind text, p_value text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; duplicate boolean;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_kind is null or p_kind not in ('serial','barcode','other') or p_value is null
     or btrim(p_value) = '' then raise exception using errcode='22023', message='invalid_input'; end if;
  if not exists(select 1 from public.assets where id=p_asset and home_id=p_home)
  then raise exception using errcode='42501', message='not_found'; end if;
  if (select count(*) from public.asset_identifiers where asset_id=p_asset) >= 10
  then raise exception using errcode='22023', message='identifier_limit'; end if;
  select exists(select 1 from public.asset_identifiers i
    where i.home_id=p_home and i.kind=p_kind and i.value_normalized=upper(btrim(p_value))
      and i.asset_id <> p_asset) into duplicate;
  insert into public.asset_identifiers(home_id, asset_id, kind, value, created_by)
  values (p_home, p_asset, p_kind, btrim(p_value), actor)
  on conflict (asset_id, kind, value_normalized) do nothing
  returning id into result;
  if result is null then
    select id into result from public.asset_identifiers
      where asset_id=p_asset and kind=p_kind and value_normalized=upper(btrim(p_value));
  end if;
  perform private.audit('asset_identifier_added', p_home, p_asset);
  return jsonb_build_object('id', result, 'duplicate_in_home', duplicate);
end $$;

create function public.remove_asset_identifier(p_home uuid, p_identifier uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  delete from public.asset_identifiers where id=p_identifier and home_id=p_home;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  perform private.audit('asset_identifier_removed', p_home, p_identifier);
end $$;

create function public.set_asset_metadata(p_home uuid, p_asset uuid, p_properties jsonb, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare current bigint; category text; version integer;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  select revision, category_code into current, category
    from public.assets where id=p_asset and home_id=p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then raise exception using errcode='40001', message='revision_conflict'; end if;
  perform private.assert_asset_properties(category, coalesce(p_properties, '{}'::jsonb));
  select template_version into version from public.asset_categories where code=category;
  insert into public.asset_metadata(asset_id, home_id, schema_version, properties, updated_by)
  values (p_asset, p_home, version, coalesce(p_properties,'{}'::jsonb), private.current_actor())
  on conflict (asset_id) do update
    set properties = excluded.properties, schema_version = excluded.schema_version,
        updated_by = excluded.updated_by, updated_at = now();
  update public.assets set revision = revision + 1, updated_at = now()
    where id = p_asset returning revision into current;
  perform private.audit('asset_metadata_updated', p_home, p_asset);
  return current;
end $$;

create function public.grant_asset_scope(p_home uuid, p_member uuid, p_asset uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if not exists(select 1 from public.home_members where home_id=p_home and user_id=p_member)
  then raise exception using errcode='42501', message='not_found'; end if;
  insert into private.member_resource_scopes(home_id, member_id, asset_id, granted_by)
  values (p_home, p_member, p_asset, private.current_actor())
  on conflict (home_id, member_id, asset_id) do nothing;
  perform private.audit('asset_scope_granted', p_home, p_asset);
end $$;

create function public.revoke_asset_scope(p_home uuid, p_member uuid, p_asset uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  delete from private.member_resource_scopes
    where home_id=p_home and member_id=p_member and asset_id=p_asset;
  perform private.audit('asset_scope_revoked', p_home, p_asset);
end $$;

-- The only asset read a VIEWER has. Columns are an allowlist, not a filtered row:
-- serial numbers, metadata, purchase date and the room are absent by construction.
create function public.list_shared_assets(p_home uuid)
returns table(id uuid, name text, category_code text, brand text, model text, condition text)
language sql stable security definer set search_path='' as $$
  select a.id, a.name, a.category_code, a.brand, a.model, a.condition
  from private.member_resource_scopes s
  join public.assets a on a.id = s.asset_id and a.home_id = s.home_id
  where s.home_id = p_home
    and s.member_id = private.current_actor()
    and private.home_role(p_home) is not null
  order by a.name, a.id
  limit 200
$$;

revoke all on function public.list_asset_categories(), public.list_feature_flags(),
  public.list_rooms(uuid), public.create_room(uuid,text,text,uuid),
  public.update_room(uuid,uuid,text,text,integer,bigint), public.delete_room(uuid,uuid),
  public.list_assets(uuid,uuid), public.get_asset(uuid,uuid),
  public.create_asset(uuid,uuid,text,text,uuid),
  public.update_asset(uuid,uuid,text,text,text,date,text,uuid,bigint),
  public.replace_asset(uuid,uuid,uuid,bigint), public.retire_asset(uuid,uuid,bigint),
  public.delete_asset(uuid,uuid), public.add_asset_identifier(uuid,uuid,text,text),
  public.remove_asset_identifier(uuid,uuid), public.set_asset_metadata(uuid,uuid,jsonb,bigint),
  public.grant_asset_scope(uuid,uuid,uuid), public.revoke_asset_scope(uuid,uuid,uuid),
  public.list_shared_assets(uuid) from public, anon;
grant execute on function public.list_asset_categories(), public.list_feature_flags(),
  public.list_rooms(uuid), public.create_room(uuid,text,text,uuid),
  public.update_room(uuid,uuid,text,text,integer,bigint), public.delete_room(uuid,uuid),
  public.list_assets(uuid,uuid), public.get_asset(uuid,uuid),
  public.create_asset(uuid,uuid,text,text,uuid),
  public.update_asset(uuid,uuid,text,text,text,date,text,uuid,bigint),
  public.replace_asset(uuid,uuid,uuid,bigint), public.retire_asset(uuid,uuid,bigint),
  public.delete_asset(uuid,uuid), public.add_asset_identifier(uuid,uuid,text,text),
  public.remove_asset_identifier(uuid,uuid), public.set_asset_metadata(uuid,uuid,jsonb,bigint),
  public.grant_asset_scope(uuid,uuid,uuid), public.revoke_asset_scope(uuid,uuid,uuid),
  public.list_shared_assets(uuid) to authenticated;
commit;
