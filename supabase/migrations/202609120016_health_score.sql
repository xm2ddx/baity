-- Phase 5b: Home Health Score HHS-1.
--
-- Deterministic and server-owned (§8, §29). The number is never produced by a
-- model, never written by a client, and never invented when the data is thin:
-- a component with no denominator is NULL and drops its weight, and a home with
-- too little coverage gets no score at all rather than a flattering one.
--
-- The formula, weights, window and rounding are the published HHS-1 contract in
-- HEALTH_SCORE.md and contracts/health-score-v1.json. Changing any of them
-- requires a new version, not an edit here.
begin;

create table public.health_score_snapshots (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  health_score_version text not null default 'HHS-1' check (health_score_version = 'HHS-1'),
  -- Which state of the home produced this number.
  source_revision bigint not null,
  as_of date not null,
  score smallint check (score is null or score between 0 and 100),
  data_coverage numeric(4,3) not null check (data_coverage between 0 and 1),
  calculation_status text not null
    check (calculation_status in ('scored','partial','insufficient_data')),
  computed_at timestamptz not null default now(),
  unique (home_id, health_score_version, source_revision, as_of),
  -- No score means insufficient data, and insufficient data never carries a score.
  constraint snapshot_status_matches_score
    check ((calculation_status = 'insufficient_data') = (score is null))
);
create index health_snapshots_home_idx
  on public.health_score_snapshots(home_id, as_of desc, computed_at desc);

-- Why the number is what it is. Reasons are codes, never invoice text or serials.
create table public.health_score_components (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null,
  snapshot_id uuid not null references public.health_score_snapshots(id) on delete cascade,
  component_code text not null check (component_code in
    ('asset_condition','maintenance','warranty','safety','critical_alerts','documentation')),
  weight smallint not null check (weight between 1 and 100),
  numerator numeric(12,4) not null check (numerator >= 0),
  denominator numeric(12,4) not null check (denominator >= 0),
  score numeric(6,3) check (score is null or score between 0 and 100),
  missing_count integer not null default 0 check (missing_count >= 0),
  reason_codes jsonb not null default '[]'::jsonb,
  unique (snapshot_id, component_code),
  constraint component_null_when_no_denominator check ((denominator = 0) = (score is null))
);

alter table public.health_score_snapshots enable row level security;
alter table public.health_score_components enable row level security;
revoke all on public.health_score_snapshots, public.health_score_components
  from public, anon, authenticated;
grant select on public.health_score_snapshots, public.health_score_components to authenticated;
create policy health_snapshots_read on public.health_score_snapshots for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy health_components_read on public.health_score_components for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));

/*
 * Computes and stores one snapshot.
 *
 * Idempotent by construction: the same (home, version, source_revision, as_of)
 * returns the existing snapshot untouched, so a repeated call cannot produce a
 * different number for the same inputs.
 */
create function public.compute_home_health(p_home uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare
  v_home public.homes;
  v_as_of date;
  v_snapshot uuid;
  v_assets integer;
  v_num numeric; v_den numeric; v_missing integer; v_reasons jsonb;
  v_applicable numeric := 0;
  v_weighted numeric := 0;
  v_score smallint;
  v_status text;
  v_window_start date;
  v_components jsonb := '[]'::jsonb;
  v_component jsonb;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  select * into v_home from public.homes where id = p_home;
  -- The day is the home's own calendar day, not the caller's.
  v_as_of := (now() at time zone v_home.timezone)::date;
  select id into v_snapshot from public.health_score_snapshots s
    where s.home_id = p_home and s.health_score_version = 'HHS-1'
      and s.source_revision = v_home.data_revision and s.as_of = v_as_of;
  if found then return v_snapshot; end if;

  v_window_start := v_as_of - 89;
  select count(*) into v_assets from public.assets
    where home_id = p_home and lifecycle = 'active';

  -- 1. asset_condition (25): unknown counts as zero and as missing data.
  select coalesce(sum(case condition when 'good' then 100 when 'fair' then 60
      when 'poor' then 20 else 0 end), 0),
    count(*) filter (where condition = 'unknown')
  into v_num, v_missing
  from public.assets where home_id = p_home and lifecycle = 'active';
  v_components := v_components || jsonb_build_array(jsonb_build_array('asset_condition', 25,
    v_num, v_assets, v_missing,
    case when v_missing > 0 then '["condition_unknown"]'::jsonb else '[]'::jsonb end));

  -- 2. maintenance (25): on-time completions over eligible work. Skipped work and
  -- late completions score zero; cancelled work is not counted at all. Overdue
  -- tasks older than the window are pulled in so old neglect cannot age out.
  select 100 * count(*) filter (
      where t.status = 'completed' and e.performed_on is not null and e.performed_on <= t.due_on),
    count(*),
    count(*) filter (where t.status = 'open')
  into v_num, v_den, v_missing
  from public.maintenance_tasks t
  left join lateral (
    select min(me.performed_on) as performed_on from public.maintenance_events me
    where me.task_id = t.id and me.event_kind = 'completed'
  ) e on true
  where t.home_id = p_home and t.status <> 'cancelled'
    and (t.due_on between v_window_start and v_as_of
      or (t.status = 'open' and t.due_on < v_window_start));
  v_components := v_components || jsonb_build_array(jsonb_build_array('maintenance', 25,
    v_num, v_den, v_missing,
    case when v_den = 0 then '["no_eligible_tasks"]'::jsonb
      when v_missing > 0 then '["open_tasks_in_window"]'::jsonb else '[]'::jsonb end));

  -- 3. warranty (15): documentation completeness, not live coverage. An expired
  -- but documented warranty does not lower it; an appliance nobody recorded
  -- anything about does. Saying "no warranty" is a complete answer.
  select 100 * count(*) filter (where complete), count(*), count(*) filter (where not complete)
  into v_num, v_den, v_missing
  from (
    select a.id,
      a.warranty_status = 'no_warranty'
      or (exists(select 1 from public.warranties w where w.asset_id = a.id)
          and not exists(select 1 from public.warranties w
            where w.asset_id = a.id
              and (w.term_kind = 'unknown'
                or (w.verified_status <> 'user_verified' and w.provenance_id is null))))
      as complete
    from public.assets a where a.home_id = p_home and a.lifecycle = 'active'
  ) as coverage;
  v_components := v_components || jsonb_build_array(jsonb_build_array('warranty', 15,
    v_num, v_den, v_missing,
    case when v_missing > 0 then '["warranty_status_unknown"]'::jsonb else '[]'::jsonb end));

  -- 4. safety (15): the same ratio over safety work only. No safety task is not
  -- a pass — it is an unanswered question, so the component is NULL.
  select 100 * count(*) filter (
      where t.status = 'completed' and e.performed_on is not null and e.performed_on <= t.due_on),
    count(*), count(*) filter (where t.status = 'open')
  into v_num, v_den, v_missing
  from public.maintenance_tasks t
  left join lateral (
    select min(me.performed_on) as performed_on from public.maintenance_events me
    where me.task_id = t.id and me.event_kind = 'completed'
  ) e on true
  where t.home_id = p_home and t.safety_required and t.status <> 'cancelled'
    and (t.due_on between v_window_start and v_as_of
      or (t.status = 'open' and t.due_on < v_window_start));
  v_components := v_components || jsonb_build_array(jsonb_build_array('safety', 15,
    v_num, v_den, v_missing,
    case when v_den = 0 then '["no_safety_tasks"]'::jsonb else '[]'::jsonb end));

  -- 5. critical_alerts (10): alerting arrives in phase 6, so there are no open
  -- alerts to count. The reason code says so; a full mark here is not a safety
  -- statement, and the UI must not read it as one.
  v_components := v_components || jsonb_build_array(jsonb_build_array('critical_alerts', 10,
    100, case when v_assets > 0 then 1 else 0 end, 0,
    '["alerting_not_implemented"]'::jsonb));

  -- 6. documentation (10): an appliance with a cleared invoice, manual or
  -- warranty document attached to it.
  select 100 * count(*) filter (where documented), count(*), count(*) filter (where not documented)
  into v_num, v_den, v_missing
  from (
    select a.id, exists(
      select 1 from public.document_links l
      join public.documents d on d.id = l.document_id and d.home_id = l.home_id
      where l.asset_id = a.id and d.state = 'ready'
        and d.kind in ('invoice','manual','warranty')) as documented
    from public.assets a where a.home_id = p_home and a.lifecycle = 'active'
  ) as documented_assets;
  v_components := v_components || jsonb_build_array(jsonb_build_array('documentation', 10,
    v_num, v_den, v_missing,
    case when v_missing > 0 then '["no_document_linked"]'::jsonb else '[]'::jsonb end));

  for v_component in select * from jsonb_array_elements(v_components) loop
    if (v_component->>3)::numeric > 0 then
      v_applicable := v_applicable + (v_component->>1)::numeric;
      v_weighted := v_weighted
        + (v_component->>1)::numeric * ((v_component->>2)::numeric / (v_component->>3)::numeric);
    end if;
  end loop;

  -- No active appliance means nothing to score, whatever the components say.
  if v_assets = 0 or v_applicable < 60 then
    v_score := null;
    v_status := 'insufficient_data';
  else
    -- Half-up rounding on the exact ratio; no intermediate rounding above.
    v_score := round(v_weighted / v_applicable)::smallint;
    v_status := case when v_applicable >= 100 then 'scored' else 'partial' end;
  end if;

  insert into public.health_score_snapshots(home_id, source_revision, as_of, score,
    data_coverage, calculation_status)
  values (p_home, v_home.data_revision, v_as_of, v_score, v_applicable / 100, v_status)
  returning id into v_snapshot;

  insert into public.health_score_components(home_id, snapshot_id, component_code, weight,
    numerator, denominator, score, missing_count, reason_codes)
  select p_home, v_snapshot, entry->>0, (entry->>1)::smallint,
    (entry->>2)::numeric, (entry->>3)::numeric,
    case when (entry->>3)::numeric > 0
      then (entry->>2)::numeric / (entry->>3)::numeric end,
    (entry->>4)::integer, entry->5
  from jsonb_array_elements(v_components) as entry;

  perform private.audit('health_score_computed', p_home, v_snapshot);
  return v_snapshot;
end $$;

-- Reading never computes: a screen shows the last stored snapshot and whether it
-- matches the home's current data, so "stale" is visible instead of hidden.
create function public.get_home_health(p_home uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when private.home_role(p_home) in ('OWNER','ADMIN','MEMBER') then (
    select jsonb_build_object(
      'version', s.health_score_version,
      'score', s.score,
      'status', s.calculation_status,
      'data_coverage', s.data_coverage,
      'as_of', s.as_of,
      'computed_at', s.computed_at,
      'source_revision', s.source_revision,
      'stale', s.source_revision <> h.data_revision,
      'components', coalesce((
        select jsonb_agg(jsonb_build_object(
          'code', c.component_code, 'weight', c.weight, 'score', c.score,
          'missing_count', c.missing_count, 'reasons', c.reason_codes)
          order by c.weight desc, c.component_code)
        from public.health_score_components c where c.snapshot_id = s.id), '[]'::jsonb))
    from public.health_score_snapshots s
    join public.homes h on h.id = s.home_id
    where s.home_id = p_home and s.health_score_version = 'HHS-1'
    order by s.as_of desc, s.computed_at desc limit 1
  ) end
$$;

revoke all on function public.compute_home_health(uuid), public.get_home_health(uuid)
  from public, anon;
grant execute on function public.compute_home_health(uuid), public.get_home_health(uuid)
  to authenticated;
commit;
