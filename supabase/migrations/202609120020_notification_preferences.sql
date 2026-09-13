-- Recipient settings and a deterministic schedule preview. No delivery queue yet.
begin;
create table public.notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  timezone text not null default 'Asia/Riyadh',
  enabled boolean not null default true,
  quiet_start time not null default '22:00',
  quiet_end time not null default '08:00',
  detail_level text not null default 'generic' check(detail_level='generic'),
  warranty_thresholds integer[] not null default '{90,30,7}',
  revision bigint not null default 1 check(revision>0)
);
alter table public.notification_preferences enable row level security;
revoke all on public.notification_preferences from public,anon,authenticated;
grant select on public.notification_preferences to authenticated;
create policy preferences_self on public.notification_preferences for select to authenticated
  using(user_id=private.current_actor());

create function public.get_notification_preferences() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); result jsonb;
begin
  select to_jsonb(p)-'user_id' into result from public.notification_preferences p where user_id=actor;
  return coalesce(result,jsonb_build_object('timezone','Asia/Riyadh','enabled',true,
    'quiet_start','22:00:00','quiet_end','08:00:00','detail_level','generic',
    'warranty_thresholds',jsonb_build_array(90,30,7),'revision',0));
end $$;

create function public.save_notification_preferences(p_timezone text,p_enabled boolean,
  p_quiet_start time,p_quiet_end time,p_thresholds integer[],p_revision bigint) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); current_revision bigint; thresholds integer[];
begin
  -- Serialize first save too, when the preferences row does not exist yet.
  perform 1 from public.profiles where id=actor for update;
  if p_timezone is null or not exists(select 1 from pg_catalog.pg_timezone_names where name=p_timezone)
    or p_enabled is null or p_quiet_start is null or p_quiet_end is null
    or p_quiet_start>=time '24:00' or p_quiet_end>=time '24:00'
    or extract(second from p_quiet_start)<>0 or extract(second from p_quiet_end)<>0
    or p_thresholds is null or cardinality(p_thresholds)>8
    or coalesce(array_ndims(p_thresholds),1)<>1
    or exists(select 1 from unnest(p_thresholds) n where n is null or n<0 or n>365)
    or (select count(distinct n) from unnest(p_thresholds) n)<>cardinality(p_thresholds)
  then raise exception using errcode='22023',message='invalid_preferences'; end if;
  select coalesce(array_agg(n order by n desc),'{}'::integer[]) into thresholds from unnest(p_thresholds) n;
  select revision into current_revision from public.notification_preferences where user_id=actor;
  if p_revision is distinct from coalesce(current_revision,0) then
    raise exception using errcode='40001',message='revision_conflict'; end if;
  insert into public.notification_preferences(user_id,timezone,enabled,quiet_start,quiet_end,warranty_thresholds)
  values(actor,p_timezone,p_enabled,p_quiet_start,p_quiet_end,thresholds)
  on conflict(user_id) do update set timezone=excluded.timezone,enabled=excluded.enabled,
    quiet_start=excluded.quiet_start,quiet_end=excluded.quiet_end,
    warranty_thresholds=excluded.warranty_thresholds,revision=notification_preferences.revision+1;
  return public.get_notification_preferences();
end $$;

-- Equal endpoints disable quiet hours. End is exclusive. Resolve ambiguous
-- civil times using PostgreSQL's documented policy for gaps and overlaps.
create function private.after_quiet_hours(p_at timestamptz,p_zone text,p_start time,p_end time)
returns timestamptz language plpgsql stable set search_path='' as $$
declare civil timestamp:=p_at at time zone p_zone; end_day date:=civil::date;
begin
  if p_start=p_end then return p_at; end if;
  if p_start<p_end then
    if civil::time<p_start or civil::time>=p_end then return p_at; end if;
  else
    if civil::time>=p_end and civil::time<p_start then return p_at; end if;
    if civil::time>=p_start then end_day:=end_day+1; end if;
  end if;
  return greatest(p_at,(end_day+p_end) at time zone p_zone);
end $$;
revoke all on function private.after_quiet_hours(timestamptz,text,time,time) from public,anon,authenticated;

create function public.preview_home_notifications(p_home uuid)
returns table(event_key text,source_kind text,source_id uuid,threshold_days integer,
  scheduled_at timestamptz,recipient_timezone text,scheduled_local text)
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); prefs jsonb:=public.get_notification_preferences();
  zone text:=prefs->>'timezone';
begin
  if private.home_role(p_home) is null or private.home_role(p_home) not in ('OWNER','ADMIN','MEMBER') then
    raise exception using errcode='42501',message='access_denied'; end if;
  if not (prefs->>'enabled')::boolean then return; end if;
  return query
  with sources as (
    select 'warranty'::text kind,w.id,w.end_date due_on,n.value::int threshold
    from public.warranties w join public.assets a on a.home_id=w.home_id and a.id=w.asset_id
    cross join jsonb_array_elements_text(prefs->'warranty_thresholds') n
    where w.home_id=p_home and a.lifecycle='active' and w.term_kind='fixed'
    union all
    select 'maintenance',t.id,t.due_on,0 from public.maintenance_tasks t
    join public.assets a on a.home_id=t.home_id and a.id=t.asset_id
    where t.home_id=p_home and a.lifecycle='active' and t.status='open'
  ), schedule as (
    select s.*,private.after_quiet_hours(((s.due_on-s.threshold)+time '09:00') at time zone zone,
      zone,(prefs->>'quiet_start')::time,(prefs->>'quiet_end')::time) at_time from sources s
    where s.due_on-s.threshold between (now() at time zone zone)::date-1
      and (now() at time zone zone)::date+365
  )
  select concat_ws(':','reminder-v1',actor,p_home,s.kind,s.id,to_char(s.due_on,'YYYY-MM-DD'),s.threshold),
    s.kind,s.id,s.threshold,s.at_time,zone,to_char(s.at_time at time zone zone,'YYYY-MM-DD HH24:MI') from schedule s
    where s.at_time>=now() and s.at_time<=now()+interval '366 days'
    order by s.at_time,s.kind,s.id,s.threshold limit 500;
end $$;
revoke all on function public.get_notification_preferences(),
  public.save_notification_preferences(text,boolean,time,time,integer[],bigint),
  public.preview_home_notifications(uuid) from public,anon;
grant execute on function public.get_notification_preferences(),
  public.save_notification_preferences(text,boolean,time,time,integer[],bigint),
  public.preview_home_notifications(uuid) to authenticated;
commit;
