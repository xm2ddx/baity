-- Phase 3: rooms, assets, identifiers, per-asset metadata and viewer scopes.
--
-- Same rules as phase 2: no client writes, every mutation is a command that takes
-- the home lock, checks the role and the expected revision, and writes an audit
-- row. Cross-home confusion is impossible by construction: a room, a replacement
-- asset and a scope target are all reached through composite keys carrying
-- home_id, so a foreign key cannot point outside its own home.
--
-- Provenance columns are deliberately absent: evidence_sources arrives in phase 4
-- and this migration refuses to create a foreign key to a table that does not
-- exist yet. Manual entry records the actor and the time, nothing more.
begin;

-- Catalog. A category only selects a template; an unknown category must never be
-- able to break the schema, so this is a table and not an enum (§3).
create table public.asset_categories (
  code text primary key check (code ~ '^[a-z][a-z0-9_]{1,39}$'),
  label_key text not null,
  template_version integer not null default 1 check (template_version > 0),
  metadata_schema jsonb not null default '{"allowed_keys":[]}'::jsonb,
  is_active boolean not null default true,
  sort_order integer not null default 100
);

insert into public.asset_categories(code, label_key, metadata_schema, sort_order) values
  ('air_conditioner','category.air_conditioner','{"allowed_keys":["capacity_btu","refrigerant","filter_type","installed_by"]}',10),
  ('water_heater','category.water_heater','{"allowed_keys":["capacity_liters","power_source","element_type"]}',20),
  ('refrigerator','category.refrigerator','{"allowed_keys":["capacity_liters","energy_rating"]}',30),
  ('freezer','category.freezer','{"allowed_keys":["capacity_liters","energy_rating"]}',40),
  ('washer','category.washer','{"allowed_keys":["capacity_kg","energy_rating"]}',50),
  ('dryer','category.dryer','{"allowed_keys":["capacity_kg","vent_type"]}',60),
  ('oven','category.oven','{"allowed_keys":["power_source","capacity_liters"]}',70),
  ('dishwasher','category.dishwasher','{"allowed_keys":["place_settings","energy_rating"]}',80),
  ('water_pump','category.water_pump','{"allowed_keys":["power_kw","flow_rate"]}',90),
  ('water_tank','category.water_tank','{"allowed_keys":["capacity_liters","material","location_note"]}',100),
  ('filter','category.filter','{"allowed_keys":["stage_count","cartridge_type"]}',110),
  ('elevator','category.elevator','{"allowed_keys":["capacity_persons","service_provider"]}',120),
  ('fire_extinguisher','category.fire_extinguisher','{"allowed_keys":["agent_type","weight_kg","inspection_due_note"]}',130),
  ('smoke_detector','category.smoke_detector','{"allowed_keys":["power_source","sensor_type"]}',140),
  ('tv','category.tv','{"allowed_keys":["screen_size_inch","panel_type"]}',150),
  ('router','category.router','{"allowed_keys":["isp","wifi_standard"]}',160),
  ('generator','category.generator','{"allowed_keys":["power_kw","fuel_type"]}',170),
  ('solar_equipment','category.solar_equipment','{"allowed_keys":["panel_count","inverter_model","capacity_kw"]}',180),
  ('other','category.other','{"allowed_keys":[]}',999);

-- Kill switches (§47). Values are server-written; the client reads an allowlist
-- and a disabled flag never grants anything on its own.
create table public.feature_flags (
  key text primary key check (key ~ '^[a-z][a-z0-9_]{1,59}$'),
  enabled boolean not null default false,
  rollout_version integer not null default 1,
  updated_at timestamptz not null default now()
);
insert into public.feature_flags(key, enabled) values
  ('home_sharing_invitations', true),
  ('sensitive_operation_reauth', true),
  ('asset_identifier_capture', true);

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  -- Free text instead of a floors table: a villa floor is a label, not an entity
  -- with its own lifecycle, and inventing one now would cost a migration later.
  floor_label text check (floor_label is null or char_length(btrim(floor_label)) between 1 and 30),
  sort_order integer not null default 100 check (sort_order between 0 and 10000),
  revision bigint not null default 1 check (revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (home_id, id)
);
create index rooms_home_idx on public.rooms(home_id, sort_order, id);

create table public.assets (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  room_id uuid,
  category_code text not null references public.asset_categories(code) on update cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  brand text check (brand is null or char_length(btrim(brand)) between 1 and 60),
  model text check (model is null or char_length(btrim(model)) between 1 and 60),
  purchased_on date,
  condition text not null default 'unknown' check (condition in ('good','fair','poor','unknown')),
  lifecycle text not null default 'active' check (lifecycle in ('active','replaced','retired')),
  replaced_by_id uuid,
  revision bigint not null default 1 check (revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (home_id, id),
  -- A room from another home cannot be referenced: the key carries home_id.
  foreign key (home_id, room_id) references public.rooms(home_id, id) on delete restrict,
  foreign key (home_id, replaced_by_id) references public.assets(home_id, id) on delete restrict,
  constraint assets_replacement_not_self check (replaced_by_id is null or replaced_by_id <> id),
  constraint assets_replacement_marks_lifecycle check (replaced_by_id is null or lifecycle = 'replaced')
);
create index assets_home_room_idx on public.assets(home_id, room_id, id);
create index assets_home_lifecycle_idx on public.assets(home_id, lifecycle, name);

-- Serial numbers are property-linked data (§23): no global uniqueness, no global
-- search, and never part of a URL or a projection for a lower role.
create table public.asset_identifiers (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  asset_id uuid not null,
  kind text not null check (kind in ('serial','barcode','other')),
  value text not null check (char_length(btrim(value)) between 1 and 120),
  value_normalized text generated always as (upper(btrim(value))) stored,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  foreign key (home_id, asset_id) references public.assets(home_id, id) on delete cascade,
  unique (asset_id, kind, value_normalized)
);
create index asset_identifiers_home_idx on public.asset_identifiers(home_id, asset_id);

create table public.asset_metadata (
  asset_id uuid primary key,
  home_id uuid not null,
  schema_version integer not null check (schema_version > 0),
  properties jsonb not null default '{}'::jsonb,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  foreign key (home_id, asset_id) references public.assets(home_id, id) on delete cascade
);

-- What a VIEWER is allowed to see, one asset at a time. Absence of a row is the
-- default, so a viewer starts with nothing rather than with the whole home.
create table private.member_resource_scopes (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  member_id uuid not null,
  asset_id uuid not null,
  permission text not null default 'read' check (permission = 'read'),
  granted_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  -- Losing membership drops the scope; deleting the asset drops it too.
  foreign key (home_id, member_id) references public.home_members(home_id, user_id) on delete cascade,
  foreign key (home_id, asset_id) references public.assets(home_id, id) on delete cascade,
  unique (home_id, member_id, asset_id)
);
create index member_scopes_lookup_idx on private.member_resource_scopes(home_id, member_id, asset_id);

alter table public.asset_categories enable row level security;
alter table public.feature_flags enable row level security;
alter table public.rooms enable row level security;
alter table public.assets enable row level security;
alter table public.asset_identifiers enable row level security;
alter table public.asset_metadata enable row level security;
alter table private.member_resource_scopes enable row level security;

revoke all on public.asset_categories, public.feature_flags, public.rooms, public.assets,
  public.asset_identifiers, public.asset_metadata from public, anon, authenticated;
revoke all on private.member_resource_scopes from public, anon, authenticated;
grant select on public.asset_categories, public.feature_flags, public.rooms, public.assets,
  public.asset_identifiers, public.asset_metadata to authenticated;

create policy categories_read on public.asset_categories for select to authenticated
  using (private.current_actor() is not null);
create policy flags_read on public.feature_flags for select to authenticated
  using (private.current_actor() is not null);

-- VIEWER is absent from every raw policy on purpose: it reads through the
-- projection command, which filters columns as well as rows (ADR-0002).
create policy rooms_read on public.rooms for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy assets_read on public.assets for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy asset_identifiers_read on public.asset_identifiers for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy asset_metadata_read on public.asset_metadata for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));

-- Validation helper: template keys only, bounded size, and no duplication of a
-- fact that already has its own column or table (§22).
create function private.assert_asset_properties(p_category text, p_properties jsonb)
-- stable, not immutable: it reads the catalog table.
returns void language plpgsql stable set search_path='' as $$
declare allowed text[]; reserved constant text[] := array['brand','model','serial','serial_number','name'];
begin
  if jsonb_typeof(p_properties) <> 'object' then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  if (select count(*) from jsonb_object_keys(p_properties)) > 32
     or octet_length(p_properties::text) > 4000 then
    raise exception using errcode='22023', message='metadata_too_large';
  end if;
  select coalesce(array_agg(value), array[]::text[]) into allowed
  from public.asset_categories c,
    lateral jsonb_array_elements_text(c.metadata_schema->'allowed_keys') as value
  where c.code = p_category;
  if exists (
    select 1 from jsonb_each_text(p_properties) as entry(key, value)
    where entry.key = any(reserved)
       or not (entry.key = any(allowed))
       or char_length(entry.value) > 200
  ) then
    raise exception using errcode='22023', message='invalid_metadata_key';
  end if;
end $$;

commit;
