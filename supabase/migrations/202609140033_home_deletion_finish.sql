begin;
-- Deleting homes whose files are all gone, for the storage worker to finish.
--
-- delete_home fences a home and queues a purge for each of its documents
-- (sweep_document_jobs). Once the last purge completes, nothing told a worker
-- which deletion job could now run finish_empty_home_deletion, so homes stayed
-- "deleting" forever and account purges waited on them.
create function public.due_home_deletions(p_limit integer default 50) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if p_limit is null or p_limit not between 1 and 200 then
    raise exception using errcode='22023', message='invalid_limit';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('job', due.id, 'home', due.home_id) order by due.created_at, due.id)
    from (
      select j.id, j.home_id, j.created_at
      from private.deletion_jobs j
      join public.homes h on h.id = j.home_id
      where j.state = 'pending' and h.lifecycle = 'deleting'
        and h.deletion_generation = j.generation
        and not exists (select 1 from public.documents d where d.home_id = j.home_id)
      order by j.created_at, j.id
      limit p_limit
    ) due), '[]'::jsonb);
end $$;

revoke all on function public.due_home_deletions(integer) from public, anon, authenticated;
grant execute on function public.due_home_deletions(integer) to service_role;
commit;
