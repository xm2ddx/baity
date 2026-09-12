-- Phase 5a commands. Plans are managed by OWNER/ADMIN; a MEMBER reads them and
-- completes or skips the work, which matches how a household actually runs.
begin;

create function public.list_maintenance_plans(p_home uuid, p_asset uuid default null)
returns table(id uuid, asset_id uuid, title text, recommendation_type text, has_evidence boolean,
  recurrence_kind text, interval_count integer, anchor_date date, schedule_version text,
  safety_required boolean, active boolean, revision bigint)
language sql stable security definer set search_path='' as $$
  select p.id, p.asset_id, p.title, p.recommendation_type, p.evidence_source_id is not null,
    p.recurrence_kind, p.interval_count, p.anchor_date, p.schedule_version,
    p.safety_required, p.active, p.revision
  from public.maintenance_plans p
  where p.home_id = p_home
    and (p_asset is null or p.asset_id = p_asset)
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by p.active desc, p.title, p.id
  limit 200
$$;

create function public.save_maintenance_plan(p_home uuid, p_asset uuid, p_title text,
  p_type text, p_evidence uuid, p_kind text, p_interval integer, p_anchor date,
  p_safety boolean, p_plan uuid, p_revision bigint, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea; receipt private.operation_receipts; current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  actor := private.current_actor();
  if p_key is null or p_title is null or p_type is null or p_kind is null or p_anchor is null
     or p_safety is null or p_type not in ('MANUFACTURER_RECOMMENDED','USER_DEFINED','SYSTEM_SUGGESTED')
     or p_kind not in ('once','day','month')
     or ((p_kind = 'once') <> (p_interval is null))
     or (p_interval is not null and (p_interval < 1 or p_interval > 120))
  then raise exception using errcode='22023', message='invalid_input'; end if;
  -- A manufacturer recommendation must carry a source that exists in this home.
  if p_type = 'MANUFACTURER_RECOMMENDED' and (p_evidence is null
     or not exists(select 1 from public.evidence_sources where id = p_evidence and home_id = p_home))
  then raise exception using errcode='22023', message='evidence_required'; end if;
  if not exists(select 1 from public.assets where id = p_asset and home_id = p_home)
  then raise exception using errcode='42501', message='not_found'; end if;

  if p_plan is null then
    request := sha256(convert_to(jsonb_build_array(p_home, p_asset, btrim(p_title), p_type,
      p_evidence, p_kind, p_interval, p_anchor, p_safety)::text, 'UTF8'));
    select * into receipt from private.operation_receipts
      where actor_id = actor and operation = 'save_maintenance_plan' and key = p_key;
    if found then
      if receipt.request_hash <> request then
        raise exception using errcode='22023', message='idempotency_conflict';
      end if;
      return receipt.result_id;
    end if;
    if (select count(*) from public.maintenance_plans where home_id = p_home) >= 500
    then raise exception using errcode='22023', message='plan_limit'; end if;
    insert into public.maintenance_plans(home_id, asset_id, title, recommendation_type,
      evidence_source_id, recurrence_kind, interval_count, anchor_date, safety_required, created_by)
    values(p_home, p_asset, btrim(p_title), p_type,
      case when p_type = 'MANUFACTURER_RECOMMENDED' then p_evidence else null end,
      p_kind, p_interval, p_anchor, p_safety, actor)
    returning id into result;
    insert into private.operation_receipts values(actor,'save_maintenance_plan',p_key,request,result,now());
    perform private.audit('maintenance_plan_created', p_home, result);
    return result;
  end if;

  select revision into current from public.maintenance_plans
    where id = p_plan and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  -- Editing a plan does not reinterpret the history it already produced; the
  -- tasks that exist keep their dates and their occurrence keys.
  update public.maintenance_plans set title = btrim(p_title), recommendation_type = p_type,
    evidence_source_id = case when p_type = 'MANUFACTURER_RECOMMENDED' then p_evidence else null end,
    recurrence_kind = p_kind, interval_count = p_interval, anchor_date = p_anchor,
    safety_required = p_safety, revision = revision + 1, updated_at = now()
  where id = p_plan;
  perform private.audit('maintenance_plan_updated', p_home, p_plan);
  return p_plan;
end $$;

-- Stopping a plan closes the work it scheduled; it never rewrites what was done.
create function public.deactivate_maintenance_plan(p_home uuid, p_plan uuid, p_revision bigint)
returns integer language plpgsql security definer set search_path='' as $$
declare current bigint; closed integer;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  select revision into current from public.maintenance_plans
    where id = p_plan and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  update public.maintenance_plans set active = false, revision = revision + 1, updated_at = now()
    where id = p_plan;
  with cancelled as (
    update public.maintenance_tasks set status = 'cancelled', cancel_reason = 'plan_deactivated',
      revision = revision + 1
    where home_id = p_home and plan_id = p_plan and status = 'open' returning 1
  ) select count(*) into closed from cancelled;
  perform private.audit('maintenance_plan_deactivated', p_home, p_plan);
  return closed;
end $$;

/*
 * Materialises occurrences up to a horizon. Safe to call repeatedly: the unique
 * occurrence index turns a duplicate into a no-op rather than a second task, so
 * a retried job cannot double a household's workload.
 */
create function public.generate_maintenance_tasks(p_home uuid, p_plan uuid, p_horizon_days integer default 180)
returns integer language plpgsql security definer set search_path='' as $$
declare plan public.maintenance_plans; horizon date; ordinal integer := 0; due date; created integer := 0;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if p_horizon_days is null or p_horizon_days < 1 or p_horizon_days > 1095
  then raise exception using errcode='22023', message='invalid_input'; end if;
  select * into plan from public.maintenance_plans where id = p_plan and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if not plan.active then raise exception using errcode='22023', message='plan_inactive'; end if;
  -- A replaced or retired appliance does not acquire new work.
  if not exists(select 1 from public.assets
    where id = plan.asset_id and home_id = p_home and lifecycle = 'active')
  then raise exception using errcode='22023', message='asset_not_active'; end if;
  horizon := current_date + p_horizon_days;

  loop
    due := private.schedule_occurrence(plan.anchor_date, plan.recurrence_kind, plan.interval_count, ordinal);
    exit when due is null or due > horizon or ordinal > 999;
    insert into public.maintenance_tasks(home_id, plan_id, asset_id, title, due_on,
      occurrence_key, safety_required)
    values(p_home, plan.id, plan.asset_id, plan.title, due,
      plan.schedule_version || ':' || ordinal, plan.safety_required)
    on conflict (plan_id, occurrence_key) where plan_id is not null do nothing;
    if found then created := created + 1; end if;
    ordinal := ordinal + 1;
  end loop;
  if created > 0 then perform private.audit('maintenance_tasks_generated', p_home, p_plan); end if;
  return created;
end $$;

create function public.list_maintenance_tasks(p_home uuid, p_status text default 'open',
  p_until date default null)
returns table(id uuid, plan_id uuid, asset_id uuid, title text, due_on date, status text,
  safety_required boolean, revision bigint, overdue boolean)
language sql stable security definer set search_path='' as $$
  select t.id, t.plan_id, t.asset_id, t.title, t.due_on, t.status, t.safety_required, t.revision,
    t.status = 'open' and t.due_on < current_date
  from public.maintenance_tasks t
  where t.home_id = p_home
    and (p_status is null or t.status = p_status)
    and (p_until is null or t.due_on <= p_until)
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by t.due_on, t.id
  limit 500
$$;

create function public.create_manual_task(p_home uuid, p_asset uuid, p_title text,
  p_due_on date, p_safety boolean, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea; receipt private.operation_receipts;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_title is null or p_due_on is null or p_safety is null
  then raise exception using errcode='22023', message='invalid_input'; end if;
  if not exists(select 1 from public.assets
    where id = p_asset and home_id = p_home and lifecycle = 'active')
  then raise exception using errcode='42501', message='not_found'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_asset, btrim(p_title), p_due_on, p_safety)::text,'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'create_manual_task' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  if (select count(*) from public.maintenance_tasks where home_id = p_home and status = 'open') >= 1000
  then raise exception using errcode='22023', message='task_limit'; end if;
  insert into public.maintenance_tasks(home_id, asset_id, title, due_on, safety_required)
  values(p_home, p_asset, btrim(p_title), p_due_on, p_safety) returning id into result;
  insert into private.operation_receipts values(actor,'create_manual_task',p_key,request,result,now());
  perform private.audit('maintenance_task_created', p_home, result);
  return result;
end $$;

-- Completion is one transaction: the event, the task state and the revision move
-- together, so a task can never be finished twice or finished without history.
create function public.complete_task(p_home uuid, p_task uuid, p_performed_on date,
  p_notes text, p_performed_by_label text, p_revision bigint, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; task public.maintenance_tasks; result uuid; request bytea;
  receipt private.operation_receipts;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_performed_on is null then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  -- Work cannot have been done tomorrow; a wrong device clock is not evidence.
  if p_performed_on > current_date then
    raise exception using errcode='22023', message='performed_in_future';
  end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_task, p_performed_on,
    btrim(p_notes), btrim(p_performed_by_label), p_revision)::text, 'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'complete_task' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  select * into task from public.maintenance_tasks
    where id = p_task and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from task.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  if task.status <> 'open' then raise exception using errcode='22023', message='task_not_open'; end if;

  insert into public.maintenance_events(home_id, asset_id, task_id, event_kind, performed_on,
    performed_by, performed_by_label, notes)
  values(p_home, task.asset_id, p_task, 'completed', p_performed_on, actor,
    nullif(btrim(p_performed_by_label), ''), nullif(btrim(p_notes), ''))
  returning id into result;
  update public.maintenance_tasks set status = 'completed', completed_at = now(),
    revision = revision + 1 where id = p_task;
  insert into private.operation_receipts values(actor,'complete_task',p_key,request,result,now());
  perform private.audit('maintenance_task_completed', p_home, p_task);
  return result;
end $$;

-- A skip is recorded as a skip, with the reason the user gave. It is never
-- counted as completed work (§9), and the health score reads it as a miss.
create function public.skip_task(p_home uuid, p_task uuid, p_reason text,
  p_revision bigint, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; task public.maintenance_tasks; result uuid; request bytea;
  receipt private.operation_receipts;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_reason is null or btrim(p_reason) = ''
     or char_length(btrim(p_reason)) > 200
  then raise exception using errcode='22023', message='skip_reason_required'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_task, btrim(p_reason), p_revision)::text,'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'skip_task' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  select * into task from public.maintenance_tasks
    where id = p_task and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from task.revision then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  if task.status <> 'open' then raise exception using errcode='22023', message='task_not_open'; end if;

  insert into public.maintenance_events(home_id, asset_id, task_id, event_kind, performed_on,
    performed_by, skipped_reason)
  values(p_home, task.asset_id, p_task, 'skipped', current_date, actor, btrim(p_reason))
  returning id into result;
  update public.maintenance_tasks set status = 'skipped', revision = revision + 1 where id = p_task;
  insert into private.operation_receipts values(actor,'skip_task',p_key,request,result,now());
  perform private.audit('maintenance_task_skipped', p_home, p_task);
  return result;
end $$;

create function public.list_maintenance_events(p_home uuid, p_asset uuid)
returns table(id uuid, task_id uuid, event_kind text, performed_on date, recorded_at timestamptz,
  performed_by_label text, notes text, skipped_reason text)
language sql stable security definer set search_path='' as $$
  select e.id, e.task_id, e.event_kind, e.performed_on, e.recorded_at, e.performed_by_label,
    e.notes, e.skipped_reason
  from public.maintenance_events e
  where e.home_id = p_home and e.asset_id = p_asset
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by e.performed_on desc, e.recorded_at desc, e.id
  limit 200
$$;

/*
 * Replacing an appliance stops its schedule.
 *
 * This replaces the phase-3 command with the same signature: the old body left
 * open tasks pointing at an appliance that is no longer in service, which would
 * keep nagging the household about a machine they already replaced. History is
 * untouched — only open work is cancelled, with the reason recorded.
 */
create or replace function public.replace_asset(p_home uuid, p_asset uuid, p_replacement uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  if p_replacement is null or p_replacement = p_asset
  then raise exception using errcode='22023', message='invalid_input'; end if;
  select revision into current from public.assets where id = p_asset and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  if not exists(select 1 from public.assets
    where id = p_replacement and home_id = p_home and lifecycle = 'active')
  then raise exception using errcode='22023', message='invalid_replacement'; end if;
  update public.assets set lifecycle = 'replaced', replaced_by_id = p_replacement,
    revision = revision + 1, updated_at = now() where id = p_asset;
  update public.maintenance_plans set active = false, revision = revision + 1, updated_at = now()
    where home_id = p_home and asset_id = p_asset and active;
  update public.maintenance_tasks set status = 'cancelled', cancel_reason = 'asset_replaced',
    revision = revision + 1
    where home_id = p_home and asset_id = p_asset and status = 'open';
  perform private.audit('asset_replaced', p_home, p_asset);
end $$;

revoke all on function public.list_maintenance_plans(uuid,uuid),
  public.save_maintenance_plan(uuid,uuid,text,text,uuid,text,integer,date,boolean,uuid,bigint,uuid),
  public.deactivate_maintenance_plan(uuid,uuid,bigint),
  public.generate_maintenance_tasks(uuid,uuid,integer),
  public.list_maintenance_tasks(uuid,text,date),
  public.create_manual_task(uuid,uuid,text,date,boolean,uuid),
  public.complete_task(uuid,uuid,date,text,text,bigint,uuid),
  public.skip_task(uuid,uuid,text,bigint,uuid),
  public.list_maintenance_events(uuid,uuid) from public, anon;
grant execute on function public.list_maintenance_plans(uuid,uuid),
  public.save_maintenance_plan(uuid,uuid,text,text,uuid,text,integer,date,boolean,uuid,bigint,uuid),
  public.deactivate_maintenance_plan(uuid,uuid,bigint),
  public.generate_maintenance_tasks(uuid,uuid,integer),
  public.list_maintenance_tasks(uuid,text,date),
  public.create_manual_task(uuid,uuid,text,date,boolean,uuid),
  public.complete_task(uuid,uuid,date,text,text,bigint,uuid),
  public.skip_task(uuid,uuid,text,bigint,uuid),
  public.list_maintenance_events(uuid,uuid) to authenticated;
commit;
