-- Preserve HHS-1 arithmetic; repair freshness and tenant integrity.
begin;
alter table public.health_score_snapshots add constraint health_snapshot_home_id_unique unique(home_id,id);
alter table public.health_score_components add constraint health_component_home_snapshot_fk
  foreign key(home_id,snapshot_id) references public.health_score_snapshots(home_id,id) on delete cascade;

create or replace function public.get_home_health(p_home uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select case when private.home_role(p_home) in ('OWNER','ADMIN','MEMBER') then (
    select jsonb_build_object(
      'version', s.health_score_version,
      'score', s.score,
      'status', s.calculation_status,
      'data_coverage', s.data_coverage,
      'as_of', s.as_of,
      'computed_at', s.computed_at,
      'source_revision', s.source_revision,
      'stale', s.source_revision <> h.data_revision or s.as_of <> (now() at time zone h.timezone)::date,
      'components', coalesce((
        select jsonb_agg(jsonb_build_object(
          'code', c.component_code, 'weight', c.weight, 'score', c.score,
          'missing_count', c.missing_count, 'reasons', c.reason_codes)
          order by c.weight desc, c.component_code)
        from public.health_score_components c where c.snapshot_id = s.id), '[]'::jsonb))
    from public.health_score_snapshots s
    join public.homes h on h.id = s.home_id
    where s.home_id = p_home and s.health_score_version = 'HHS-1'
    order by s.as_of desc, s.computed_at desc limit 1
  ) end
$$;

commit;
