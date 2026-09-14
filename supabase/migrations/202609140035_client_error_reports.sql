begin;
-- Crash and failure reports from the app, without personal data.
--
-- A report is only codes the app already logs on its allowlist (AppLog): an
-- event code, an error class name, a machine error code, the app version and
-- the platform, with a repeat count. No message text, stack trace, id, device
-- identifier or free text can be stored: every column is shape-checked here,
-- and unknown keys are refused. Reports are kept 30 days, and the only reader
-- is a server-side summary that returns counts, never who reported them.
create table private.client_error_reports (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  received_at timestamptz not null default now(),
  event_code text not null check (event_code ~ '^[a-z][a-z0-9_]{0,63}$'),
  error_type text check (error_type is null or error_type ~ '^_?[A-Za-z][A-Za-z0-9_]{0,63}$'),
  error_code text check (error_code is null or (error_code ~ '^[A-Za-z][A-Za-z0-9_.]{0,47}$' and error_code !~ '[0-9]{4,}')),
  app_version text not null check (app_version ~ '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(\+[0-9]{1,6})?$'),
  platform text not null check (platform in ('android','ios')),
  occurrences integer not null default 1 check (occurrences between 1 and 1000)
);
alter table private.client_error_reports enable row level security;
revoke all on private.client_error_reports from public, anon, authenticated;
create index client_error_reports_user_id_received_idx on private.client_error_reports(user_id, received_at);
create index client_error_reports_received_idx on private.client_error_reports(received_at);

create function public.report_client_errors(p_reports jsonb) returns integer
language plpgsql security definer set search_path='' as $$
declare v_actor uuid := private.session_actor(); item jsonb; recent integer; accepted integer := 0;
begin
  if v_actor is null then raise exception using errcode='42501', message='unauthenticated'; end if;
  if p_reports is null or jsonb_typeof(p_reports) <> 'array'
    or jsonb_array_length(p_reports) not between 1 and 20 then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  select count(*) into recent from private.client_error_reports
    where user_id = v_actor and received_at > now() - interval '1 hour';
  if recent + jsonb_array_length(p_reports) > 60 then
    raise exception using errcode='22023', message='report_limit';
  end if;
  for item in select value from jsonb_array_elements(p_reports) loop
    if jsonb_typeof(item) <> 'object' or exists (
      select 1 from jsonb_each(item) e
      where e.key not in ('event_code','error_type','error_code','app_version','platform','occurrences')
        or (e.key = 'occurrences' and jsonb_typeof(e.value) <> 'number')
        or (e.key <> 'occurrences' and jsonb_typeof(e.value) not in ('string','null'))
    ) then
      raise exception using errcode='22023', message='invalid_input';
    end if;
    insert into private.client_error_reports(user_id, event_code, error_type, error_code, app_version, platform, occurrences)
    values (v_actor, item->>'event_code', item->>'error_type', item->>'error_code', item->>'app_version',
      item->>'platform', coalesce((item->>'occurrences')::integer, 1));
    accepted := accepted + 1;
  end loop;
  return accepted;
end $$;

-- Counts per code and version for the operator, never per person.
create function public.client_error_summary(p_days integer default 7) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if p_days is null or p_days not between 1 and 30 then
    raise exception using errcode='22023', message='invalid_limit';
  end if;
  return coalesce((
    select jsonb_agg(row_to_json(s) order by s.occurrences desc, s.event_code)
    from (
      select r.event_code, r.error_type, r.error_code, r.app_version, r.platform,
        sum(r.occurrences)::integer as occurrences, count(distinct r.user_id)::integer as people
      from private.client_error_reports r
      where r.received_at > now() - make_interval(days => p_days)
      group by r.event_code, r.error_type, r.error_code, r.app_version, r.platform
    ) s), '[]'::jsonb);
end $$;

create function public.purge_client_error_reports() returns integer
language plpgsql security definer set search_path='' as $$
declare removed integer;
begin
  delete from private.client_error_reports where received_at < now() - interval '30 days';
  get diagnostics removed = row_count;
  return removed;
end $$;

revoke all on function public.report_client_errors(jsonb), public.client_error_summary(integer),
  public.purge_client_error_reports() from public, anon, authenticated;
grant execute on function public.report_client_errors(jsonb) to authenticated;
grant execute on function public.client_error_summary(integer), public.purge_client_error_reports() to service_role;
commit;
