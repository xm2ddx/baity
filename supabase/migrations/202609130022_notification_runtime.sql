begin;
-- PostgREST max_rows is 200 in config.toml. Return ONE JSON value containing
-- the already bounded feed, preserving the mobile wire shape (a JSON array).
alter function public.list_home_attention(uuid) set schema private;
revoke all on function private.list_home_attention(uuid) from public,anon,authenticated;
create function public.list_home_attention(p_home uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(r) order by r.due_on,r.source_kind,r.source_id),'[]'::jsonb)
    from private.list_home_attention(p_home) r
$$;
alter function public.preview_home_notifications(uuid) set schema private;
revoke all on function private.preview_home_notifications(uuid) from public,anon,authenticated;
create function public.preview_home_notifications(p_home uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(r) order by r.scheduled_at,r.source_kind,r.source_id,r.threshold_days),'[]'::jsonb)
    from private.preview_home_notifications(p_home) r
$$;
revoke all on function public.list_home_attention(uuid),public.preview_home_notifications(uuid) from public,anon;
grant execute on function public.list_home_attention(uuid),public.preview_home_notifications(uuid) to authenticated;

-- Includes deleting homes so pending work can be cancelled. Keyset, not OFFSET:
-- a home deleted between pages cannot shift the next page and skip another.
create function public.notification_home_page(p_after uuid default null,p_limit integer default 100)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if p_limit is null or p_limit<1 or p_limit>200 then
    raise exception using errcode='22023',message='invalid_page_size'; end if;
  select coalesce(jsonb_agg(r.id order by r.id),'[]'::jsonb) into result from (
    select id from public.homes where p_after is null or id>p_after order by id limit p_limit
  ) r;
  return result;
end $$;
revoke all on function public.notification_home_page(uuid,integer) from public,anon,authenticated;
grant execute on function public.notification_home_page(uuid,integer) to service_role;
commit;
