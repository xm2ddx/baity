-- Phase 6a: a live in-app projection, not a push delivery queue.
-- A source has exactly one row. Resolving/editing it changes the next read.
begin;
create function public.list_home_attention(p_home uuid)
returns table(source_kind text, source_id uuid, asset_id uuid, asset_name text,
  title text, due_on date, days_remaining integer, priority text)
language plpgsql stable security definer set search_path='' as $$
declare today date;
begin
  if private.home_role(p_home) is null or
    private.home_role(p_home) not in ('OWNER','ADMIN','MEMBER') then
    raise exception 'Access denied' using errcode='42501';
  end if;
  select (now() at time zone h.timezone)::date into today
    from public.homes h where h.id=p_home;
  return query
    with sources as (
      select 'maintenance'::text kind, t.id, a.id aid, a.name aname,
        t.title label, t.due_on deadline
      from public.maintenance_tasks t
      join public.assets a on a.home_id=t.home_id and a.id=t.asset_id
      where t.home_id=p_home and a.lifecycle='active' and t.status='open'
        and t.due_on <= today+90
      union all
      select 'warranty'::text, w.id, a.id, a.name, w.coverage_scope, w.end_date
      from public.warranties w
      join public.assets a on a.home_id=w.home_id and a.id=w.asset_id
      where w.home_id=p_home and a.lifecycle='active' and w.term_kind='fixed'
        and w.end_date between today and today+90
    )
    select s.kind,s.id,s.aid,s.aname,s.label,s.deadline,s.deadline-today,
      case when s.deadline <= today then 'urgent'
        when s.deadline <= today+30 then 'soon' else 'later' end
    from sources s order by s.deadline,s.kind,s.id limit 500;
end $$;
revoke all on function public.list_home_attention(uuid) from public,anon;
grant execute on function public.list_home_attention(uuid) to authenticated;
commit;
