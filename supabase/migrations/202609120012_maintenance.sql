-- Phase 5a: maintenance plans, their occurrences, and the history they produce.
--
-- schedule-v1 (docs/MAINTENANCE_RULES.md). Two rules decide everything here:
-- a manufacturer recommendation without a source is not a manufacturer
-- recommendation (§7), and a skipped task is not a completed one (§9).
begin;

create table public.maintenance_plans (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  asset_id uuid not null,
  title text not null check(char_length(btrim(title)) between 1 and 120),
  recommendation_type text not null
    check(recommendation_type in ('MANUFACTURER_RECOMMENDED','USER_DEFINED','SYSTEM_SUGGESTED')),
  evidence_source_id uuid,
  recurrence_kind text not null check(recurrence_kind in ('once','day','month')),
  interval_count integer check(interval_count is null or interval_count between 1 and 120),
  anchor_date date not null,
  schedule_version text not null default 'schedule-v1' check(schedule_version = 'schedule-v1'),
  safety_required boolean not null default false,
  active boolean not null default true,
  revision bigint not null default 1 check(revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(home_id, id),
  foreign key(home_id, asset_id) references public.assets(home_id, id) on delete restrict,
  foreign key(home_id, evidence_source_id) references public.evidence_sources(home_id, id) on delete restrict,
  -- The product refuses to print a company's name next to an interval it cannot
  -- source. The database refuses it too, so no command can forget the rule.
  constraint plan_manufacturer_needs_evidence
    check(recommendation_type <> 'MANUFACTURER_RECOMMENDED' or evidence_source_id is not null),
  constraint plan_interval_matches_kind check((recurrence_kind = 'once') = (interval_count is null))
);
create index maintenance_plans_home_idx on public.maintenance_plans(home_id, asset_id, active);

create table public.maintenance_tasks (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  plan_id uuid,
  asset_id uuid not null,
  title text not null check(char_length(btrim(title)) between 1 and 120),
  due_on date not null,
  -- schedule_version + ordinal. Retrying generation cannot create a second copy
  -- of the same occurrence, which is what the unique index below enforces.
  occurrence_key text check(occurrence_key is null or occurrence_key ~ '^schedule-v1:[0-9]{1,4}$'),
  status text not null default 'open' check(status in ('open','completed','skipped','cancelled')),
  safety_required boolean not null default false,
  completed_at timestamptz,
  cancel_reason text
    check(cancel_reason is null or cancel_reason in ('asset_replaced','plan_deactivated')),
  revision bigint not null default 1 check(revision > 0),
  created_at timestamptz not null default now(),
  unique(home_id, id),
  foreign key(home_id, asset_id) references public.assets(home_id, id) on delete restrict,
  foreign key(home_id, plan_id) references public.maintenance_plans(home_id, id) on delete restrict,
  constraint task_plan_has_occurrence check((plan_id is null) = (occurrence_key is null)),
  constraint task_completed_has_time check((status = 'completed') = (completed_at is not null)),
  constraint task_cancel_reason_only_when_cancelled
    check(cancel_reason is null or status = 'cancelled')
);
create unique index maintenance_task_occurrence_unique
  on public.maintenance_tasks(plan_id, occurrence_key) where plan_id is not null;
create index maintenance_tasks_queue_idx on public.maintenance_tasks(home_id, status, due_on);

-- History is append-only: a correction is a new event, never an edited one.
create table public.maintenance_events (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  asset_id uuid not null,
  task_id uuid,
  event_kind text not null check(event_kind in ('completed','skipped','repair','replacement','note')),
  performed_on date not null,
  recorded_at timestamptz not null default now(),
  performed_by uuid references public.profiles(id) on delete set null,
  -- A technician's name is free text the user typed; it is not an account.
  performed_by_label text
    check(performed_by_label is null or char_length(btrim(performed_by_label)) between 1 and 120),
  notes text check(notes is null or char_length(notes) <= 2000),
  skipped_reason text
    check(skipped_reason is null or char_length(btrim(skipped_reason)) between 1 and 200),
  foreign key(home_id, asset_id) references public.assets(home_id, id) on delete restrict,
  foreign key(home_id, task_id) references public.maintenance_tasks(home_id, id) on delete restrict,
  constraint event_skip_has_reason check(event_kind <> 'skipped' or skipped_reason is not null)
);
create index maintenance_events_history_idx
  on public.maintenance_events(home_id, asset_id, performed_on desc, id);

/*
 * schedule-v1 occurrence arithmetic.
 *
 * Occurrence N is computed from the original anchor, never from the previous
 * result, so a short month cannot shorten the whole series. The day of month is
 * min(anchor day, last day of the target month):
 *   31 Jan → 28 Feb (29 in a leap year) → 31 Mar, not 28 Feb → 28 Mar.
 * Changing this changes stored history, so it belongs to the schedule version.
 */
create function private.schedule_occurrence(
  p_anchor date, p_kind text, p_interval integer, p_ordinal integer
) returns date language sql immutable set search_path='' as $$
  select case
    when p_anchor is null or p_ordinal is null or p_ordinal < 0 then null
    when p_kind = 'once' then case when p_ordinal = 0 then p_anchor end
    when p_kind = 'day' and p_interval > 0 then p_anchor + (p_interval * p_ordinal)
    when p_kind = 'month' and p_interval > 0 then (
      select target
        + least(
            extract(day from p_anchor)::int,
            extract(day from (target + interval '1 month' - interval '1 day'))::int
          )
        - 1
      from (
        select (date_trunc('month', p_anchor::timestamp)
                + make_interval(months => p_interval * p_ordinal))::date as target
      ) as month_start
    )
  end
$$;
revoke all on function private.schedule_occurrence(date, text, integer, integer)
  from public, anon, authenticated;

alter table public.maintenance_plans enable row level security;
alter table public.maintenance_tasks enable row level security;
alter table public.maintenance_events enable row level security;
revoke all on public.maintenance_plans, public.maintenance_tasks, public.maintenance_events
  from public, anon, authenticated;
grant select on public.maintenance_plans, public.maintenance_tasks, public.maintenance_events
  to authenticated;

-- VIEWER is absent here as everywhere else: a schedule reveals when a home is
-- unattended, which is not part of a read-only guest's scope.
create policy maintenance_plans_read on public.maintenance_plans for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy maintenance_tasks_read on public.maintenance_tasks for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
create policy maintenance_events_read on public.maintenance_events for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));
commit;
