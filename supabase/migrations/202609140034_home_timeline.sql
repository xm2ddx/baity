begin;
-- The home's history for the «السجل» tab: maintenance events, expenses and
-- finalized inspections, newest first, in one read.
--
-- Visibility is the union of what each source's own list already allows:
-- OWNER/ADMIN/MEMBER read maintenance events and expenses; an inspection shows
-- to OWNER/ADMIN, or to the member who created it. A VIEWER gets nothing here.
-- The cursor is (occurred_on, sort_key, source_id), so a page boundary inside
-- one day neither repeats nor skips an entry.
create function public.list_home_timeline(p_home uuid, p_before date default null,
  p_before_key timestamptz default null, p_before_id uuid default null,
  p_limit integer default 60) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_role text := private.home_role(p_home); v_actor uuid := private.current_actor();
begin
  if v_role is null or v_role not in ('OWNER','ADMIN','MEMBER') then
    raise exception using errcode='42501', message='access_denied';
  end if;
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode='22023', message='invalid_limit';
  end if;
  if (p_before is null) <> (p_before_key is null) or (p_before is null) <> (p_before_id is null) then
    raise exception using errcode='22023', message='invalid_input';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'kind', page.kind, 'subkind', page.subkind, 'occurred_on', page.occurred_on,
      'sort_key', page.sort_key, 'source_id', page.source_id, 'asset_name', page.asset_name,
      'title', page.title, 'amount', page.amount, 'currency_code', page.currency_code)
      order by page.occurred_on desc, page.sort_key desc, page.source_id desc)
    from (
      select * from (
        select 'maintenance'::text as kind, m.event_kind as subkind, m.performed_on as occurred_on,
          m.recorded_at as sort_key, m.id as source_id, a.name as asset_name, t.title as title,
          null::text as amount, null::text as currency_code
        from public.maintenance_events m
        join public.assets a on a.home_id = m.home_id and a.id = m.asset_id
        left join public.maintenance_tasks t on t.home_id = m.home_id and t.id = m.task_id
        where m.home_id = p_home
        union all
        select 'expense', x.expense_kind, x.occurred_on, x.created_at, x.id, a.name, null,
          x.amount::text, x.currency_code::text
        from public.expenses x
        left join public.assets a on a.home_id = x.home_id and a.id = x.asset_id
        where x.home_id = p_home
        union all
        select 'inspection', r.kind, (r.server_finalized_at at time zone h.timezone)::date,
          r.server_finalized_at, r.id, null, null, null, null
        from public.inspection_reports r
        join public.homes h on h.id = r.home_id
        where r.home_id = p_home and r.state = 'finalized'
          and (v_role in ('OWNER','ADMIN') or r.creator_id = v_actor)
      ) events
      where p_before is null
        or (events.occurred_on, events.sort_key, events.source_id) < (p_before, p_before_key, p_before_id)
      order by events.occurred_on desc, events.sort_key desc, events.source_id desc
      limit p_limit
    ) page), '[]'::jsonb);
end $$;

revoke all on function public.list_home_timeline(uuid, date, timestamptz, uuid, integer) from public, anon;
grant execute on function public.list_home_timeline(uuid, date, timestamptz, uuid, integer) to authenticated;
commit;
