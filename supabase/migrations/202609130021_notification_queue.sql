-- Phase 6c: durable reminders. Provider acceptance is NOT device delivery.
begin;
create table public.alerts (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  asset_id uuid not null,
  task_id uuid,
  warranty_id uuid,
  kind text not null check(kind in ('maintenance','warranty')),
  due_on date not null,
  dedupe_key text not null,
  source_version text not null default 'reminder-v1' check(source_version='reminder-v1'),
  state text not null default 'open' check(state in ('open','withdrawn')),
  unique(home_id,id), unique(home_id,dedupe_key),
  foreign key(home_id,asset_id) references public.assets(home_id,id) on delete cascade,
  foreign key(home_id,task_id) references public.maintenance_tasks(home_id,id) on delete cascade,
  foreign key(home_id,warranty_id) references public.warranties(home_id,id) on delete cascade,
  check((kind='maintenance' and task_id is not null and warranty_id is null)
    or (kind='warranty' and warranty_id is not null and task_id is null))
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  alert_id uuid not null,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  event_key text not null unique,
  channel text not null default 'push' check(channel='push'),
  schedule_version text not null default 'reminder-v1' check(schedule_version='reminder-v1'),
  threshold_days integer not null check(threshold_days between 0 and 365),
  generation bigint not null,
  scheduled_at timestamptz not null,
  next_attempt_at timestamptz not null,
  state text not null default 'queued'
    check(state in ('queued','leased','sending','accepted','failed','cancelled','uncertain')),
  attempts integer not null default 0 check(attempts between 0 and 5),
  lease_token uuid,
  leased_until timestamptz,
  accepted_at timestamptz,
  provider_message_id text check(length(provider_message_id)<=200),
  foreign key(home_id,alert_id) references public.alerts(home_id,id) on delete cascade,
  check((state in ('leased','sending'))=(lease_token is not null and leased_until is not null)),
  check((state='accepted')=(accepted_at is not null))
);
create index notifications_ready_idx on public.notifications(next_attempt_at,id)
  where state in ('queued','leased');
create index notifications_home_idx on public.notifications(home_id);
alter table public.alerts enable row level security;
alter table public.notifications enable row level security;
revoke all on public.alerts,public.notifications from public,anon,authenticated;
-- Clients get only a minimal status projection through an RPC below.

create function private.reminder_candidates(p_home uuid)
returns table(recipient_id uuid,asset_id uuid,kind text,source_id uuid,due_on date,
  threshold_days integer,event_key text,alert_key text,scheduled_at timestamptz,
  generation bigint,timezone text,quiet_start time,quiet_end time)
language sql stable set search_path='' as $$
  with recipients as (
    select h.owner_id user_id from public.homes h where h.id=p_home
    union select m.user_id from public.home_members m where m.home_id=p_home and m.role in ('ADMIN','MEMBER')
  ), prefs as (
    select r.user_id,coalesce(p.timezone,'Asia/Riyadh') zone,
      coalesce(p.quiet_start,time '22:00') qs,coalesce(p.quiet_end,time '08:00') qe,
      coalesce(p.warranty_thresholds,array[90,30,7]) thresholds
    from recipients r join public.profiles profile on profile.id=r.user_id and profile.status='active'
    left join public.notification_preferences p on p.user_id=r.user_id
    where coalesce(p.enabled,true)
  ), sources as (
    select 'warranty'::text kind,w.id,w.asset_id,w.end_date due_on
    from public.warranties w where w.home_id=p_home and w.term_kind='fixed'
    union all select 'maintenance',t.id,t.asset_id,t.due_on from public.maintenance_tasks t
      where t.home_id=p_home and t.status='open'
  ), expanded as (
    select p.*,s.*,n.threshold,h.deletion_generation gen,
      private.after_quiet_hours(((s.due_on-n.threshold)+time '09:00') at time zone p.zone,p.zone,p.qs,p.qe) at_time
    from sources s join public.assets a on a.home_id=p_home and a.id=s.asset_id and a.lifecycle='active'
    join public.homes h on h.id=p_home and h.lifecycle='active'
    cross join prefs p cross join lateral unnest(case when s.kind='warranty' then p.thresholds else array[0] end) n(threshold)
    where s.due_on-n.threshold between (now() at time zone p.zone)::date-2 and (now() at time zone p.zone)::date+365
  )
  select e.user_id,e.asset_id,e.kind,e.id,e.due_on,e.threshold,
    concat_ws(':','reminder-v1',e.user_id,p_home,e.kind,e.id,to_char(e.due_on,'YYYY-MM-DD'),e.threshold),
    concat_ws(':',e.kind,e.id,to_char(e.due_on,'YYYY-MM-DD')),
    e.at_time,e.gen,e.zone,e.qs,e.qe from expanded e
    where e.at_time>=now()-interval '24 hours' and e.at_time<=now()+interval '366 days'
$$;
revoke all on function private.reminder_candidates(uuid) from public,anon,authenticated;

-- A scheduler must enumerate ALL homes; this per-home operation has no preview
-- limit. Retries update pending schedules but never reopen terminal events.
create function public.sync_home_notifications(p_home uuid) returns integer
language plpgsql security definer set search_path='' as $$
declare c record; alert uuid; total integer:=0;
begin
  perform 1 from public.homes where id=p_home for update;
  if not found then return 0; end if;
  update public.notifications n set state='cancelled',lease_token=null,leased_until=null
    where n.home_id=p_home and n.state in ('queued','leased') and not exists(
      select 1 from private.reminder_candidates(p_home) live where live.event_key=n.event_key and live.generation=n.generation);
  update public.alerts a set state='withdrawn' where a.home_id=p_home and not exists(
    select 1 from private.reminder_candidates(p_home) live where live.alert_key=a.dedupe_key);
  for c in select * from private.reminder_candidates(p_home) loop
    insert into public.alerts(home_id,asset_id,task_id,warranty_id,kind,due_on,dedupe_key)
      values(p_home,c.asset_id,case when c.kind='maintenance' then c.source_id end,
        case when c.kind='warranty' then c.source_id end,c.kind,c.due_on,c.alert_key)
      on conflict(home_id,dedupe_key) do update set state='open' returning id into alert;
    insert into public.notifications(home_id,alert_id,recipient_id,event_key,threshold_days,generation,scheduled_at,next_attempt_at)
      values(p_home,alert,c.recipient_id,c.event_key,c.threshold_days,c.generation,c.scheduled_at,c.scheduled_at)
      on conflict(event_key) do update set scheduled_at=excluded.scheduled_at,
        next_attempt_at=greatest(excluded.scheduled_at,case when notifications.attempts>0 then notifications.next_attempt_at else excluded.scheduled_at end),
        state='queued',lease_token=null,leased_until=null
      where notifications.state in ('queued','leased') and notifications.scheduled_at<>excluded.scheduled_at;
    total:=total+1;
  end loop;
  return total;
end $$;

-- Revalidate live source, membership, settings and deletion fence for ONE job.
-- Always called with the home and notification locked in that order.
create function private.check_notification(p_id uuid) returns boolean
language plpgsql set search_path='' as $$
declare n public.notifications; c record; allowed_at timestamptz;
begin
  select * into n from public.notifications where id=p_id;
  select * into c from private.reminder_candidates(n.home_id) candidate
    where candidate.event_key=n.event_key and candidate.generation=n.generation;
  if not found then
    update public.notifications set state='cancelled',lease_token=null,leased_until=null where id=p_id;
    return false;
  end if;
  allowed_at:=greatest(c.scheduled_at,private.after_quiet_hours(now(),c.timezone,c.quiet_start,c.quiet_end));
  if allowed_at>now() then
    update public.notifications set state='queued',scheduled_at=c.scheduled_at,
      next_attempt_at=greatest(next_attempt_at,allowed_at),lease_token=null,leased_until=null where id=p_id;
    return false;
  end if;
  return true;
end $$;
revoke all on function private.check_notification(uuid) from public,anon,authenticated;

create function public.lease_notification() returns jsonb
language plpgsql security definer set search_path='' as $$
declare candidate record; n public.notifications;
begin
  -- An expired send might have reached the provider. Never blindly resend it.
  update public.notifications set state='uncertain',lease_token=null,leased_until=null
    where state='sending' and leased_until<=now();
  for candidate in select id,home_id from public.notifications
    where (state='queued' and next_attempt_at<=now()) or (state='leased' and leased_until<=now())
    order by next_attempt_at,id limit 100 loop
    perform 1 from public.homes where id=candidate.home_id for update;
    select * into n from public.notifications where id=candidate.id for update skip locked;
    if not found or n.state not in ('queued','leased') or (n.state='leased' and n.leased_until>now())
      or (n.state='queued' and n.next_attempt_at>now()) then continue; end if;
    if not private.check_notification(n.id) then continue; end if;
    update public.notifications set state='leased',lease_token=gen_random_uuid(),leased_until=now()+interval '1 minute'
      where id=n.id returning * into n;
    return jsonb_build_object('id',n.id,'lease',n.lease_token);
  end loop;
  return null;
end $$;

create function public.begin_notification_send(p_id uuid,p_lease uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare n public.notifications; home uuid;
begin
  select home_id into home from public.notifications where id=p_id;
  perform 1 from public.homes where id=home for update;
  select * into n from public.notifications where id=p_id for update;
  if not found or n.state<>'leased' or n.lease_token is distinct from p_lease or n.leased_until<=now() then return null; end if;
  if not private.check_notification(n.id) then return null; end if;
  if n.attempts>=5 then
    update public.notifications set state='failed',lease_token=null,leased_until=null where id=p_id;
    return null;
  end if;
  update public.notifications set state='sending',attempts=attempts+1,leased_until=now()+interval '1 minute' where id=p_id;
  return jsonb_build_object('recipient',n.recipient_id,'event_key',n.event_key,
    'title','بيتي','body','لديك تذكير جديد. افتح التطبيق للاطلاع عليه.');
end $$;

create function public.finish_notification_send(p_id uuid,p_lease uuid,p_result text,p_provider_id text default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare n public.notifications;
begin
  if p_result is null or p_result not in ('accepted','retryable','failed','uncertain')
    or length(p_provider_id)>200 or (p_result='accepted' and nullif(btrim(p_provider_id),'') is null)
    then raise exception using errcode='22023',message='invalid_result'; end if;
  select * into n from public.notifications where id=p_id for update;
  if not found or n.state<>'sending' or n.lease_token is distinct from p_lease or n.leased_until<=now() then return false; end if;
  update public.notifications set state=case when p_result='retryable' then
      case when n.attempts>=5 then 'failed' else 'queued' end else p_result end,
    next_attempt_at=case when p_result='retryable' then now()+make_interval(secs=>60*power(2,n.attempts-1)::integer) else next_attempt_at end,
    accepted_at=case when p_result='accepted' then now() end,
    provider_message_id=case when p_result='accepted' then p_provider_id end,
    lease_token=null,leased_until=null where id=p_id;
  return true;
end $$;

revoke all on function public.sync_home_notifications(uuid),public.lease_notification(),
  public.begin_notification_send(uuid,uuid),public.finish_notification_send(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.sync_home_notifications(uuid),public.lease_notification(),
  public.begin_notification_send(uuid,uuid),public.finish_notification_send(uuid,uuid,text,text) to service_role;

create function public.get_notification_status(p_home uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); result jsonb;
begin
  if private.home_role(p_home) is null or private.home_role(p_home) not in ('OWNER','ADMIN','MEMBER') then
    raise exception using errcode='42501',message='access_denied'; end if;
  select coalesce(jsonb_object_agg(s.state,s.total),'{}'::jsonb) into result from (
    select n.state,count(*) total from public.notifications n
    where n.home_id=p_home and n.recipient_id=actor group by n.state) s;
  return result;
end $$;
revoke all on function public.get_notification_status(uuid) from public,anon;
grant execute on function public.get_notification_status(uuid) to authenticated;
commit;
