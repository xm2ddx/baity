-- Phase 5b groundwork: the two inputs the health score needs and could not get.
--
-- 1. An appliance may honestly have no warranty. Without a way to say so, the
--    documentation of every such appliance stays "unknown" forever and the score
--    punishes a user for a fact they already know (§8). Saying it is a user
--    statement, stamped by the server, never an inference from silence.
-- 2. The score must be reproducible and its staleness visible, so the home
--    carries a data revision that every contributing write bumps.
begin;

alter table public.assets
  add column warranty_status text not null default 'unknown'
    check (warranty_status in ('unknown','has_coverage','no_warranty')),
  add column warranty_status_verified_at timestamptz,
  add constraint asset_warranty_status_verified
    check ((warranty_status = 'unknown') = (warranty_status_verified_at is null));

-- The claim is the user's; the timestamp is the server's.
create function public.set_asset_warranty_status(p_home uuid, p_asset uuid, p_status text, p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  if p_status is null or p_status not in ('unknown','has_coverage','no_warranty')
  then raise exception using errcode='22023', message='invalid_input'; end if;
  select revision into current from public.assets where id = p_asset and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  update public.assets set
    warranty_status = p_status,
    warranty_status_verified_at = case when p_status = 'unknown' then null else now() end,
    revision = revision + 1, updated_at = now()
  where id = p_asset returning revision into current;
  perform private.audit('asset_warranty_status_set', p_home, p_asset);
  return current;
end $$;
revoke all on function public.set_asset_warranty_status(uuid,uuid,text,bigint) from public, anon;
grant execute on function public.set_asset_warranty_status(uuid,uuid,text,bigint) to authenticated;

/*
 * Home data revision.
 *
 * A score is only reproducible if the inputs it was computed from can be
 * identified. Every write that can move a component bumps this counter, so the
 * same revision always yields the same score, and a snapshot from an older
 * revision is visibly stale rather than silently wrong.
 */
alter table public.homes add column data_revision bigint not null default 1 check (data_revision > 0);

create function private.bump_home_data_revision() returns trigger
language plpgsql security definer set search_path='' as $$
declare target uuid := coalesce(new.home_id, old.home_id);
begin
  update public.homes set data_revision = data_revision + 1 where id = target;
  return null;
end $$;
revoke all on function private.bump_home_data_revision() from public, anon, authenticated;

create trigger assets_bump_home_revision after insert or update or delete on public.assets
  for each row execute function private.bump_home_data_revision();
create trigger tasks_bump_home_revision after insert or update or delete on public.maintenance_tasks
  for each row execute function private.bump_home_data_revision();
create trigger events_bump_home_revision after insert or update or delete on public.maintenance_events
  for each row execute function private.bump_home_data_revision();
create trigger warranties_bump_home_revision after insert or update or delete on public.warranties
  for each row execute function private.bump_home_data_revision();
create trigger documents_bump_home_revision after insert or update or delete on public.documents
  for each row execute function private.bump_home_data_revision();
create trigger document_links_bump_home_revision after insert or update or delete on public.document_links
  for each row execute function private.bump_home_data_revision();
commit;
