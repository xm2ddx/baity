-- Phase 2: read-only household directory queries.
-- Names are personal data, so enumeration stays with OWNER/ADMIN; MEMBER/VIEWER
-- only ever see their own row. Non-members receive an empty set, never an
-- existence signal. Invitation tokens are write-once and never readable.
begin;

create function public.list_home_members(p_home uuid)
returns table(user_id uuid, display_name text, role text, joined_at timestamptz)
language sql stable security definer set search_path='' as $$
  with actor as (select private.current_actor() as id),
  viewer_role as (select private.home_role(p_home) as role),
  directory as (
    select h.owner_id as user_id, 'OWNER'::text as role, h.created_at as joined_at
    from public.homes h where h.id = p_home and h.lifecycle = 'active'
    union all
    select m.user_id, m.role, m.created_at
    from public.home_members m
    join public.homes h on h.id = m.home_id and h.lifecycle = 'active'
    where m.home_id = p_home
  )
  select d.user_id, p.display_name, d.role, d.joined_at
  from directory d
  join public.profiles p on p.id = d.user_id and p.status = 'active'
  cross join viewer_role v cross join actor a
  where v.role is not null
    and (v.role in ('OWNER','ADMIN') or d.user_id = a.id)
  order by case d.role when 'OWNER' then 0 when 'ADMIN' then 1 when 'MEMBER' then 2 else 3 end,
    d.joined_at, d.user_id
  limit 100
$$;

create function public.list_home_invitations(p_home uuid)
returns table(id uuid, invited_email text, role text, state text, expires_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path='' as $$
  select i.id, i.invited_email, i.role,
    case when i.revoked_at is not null then 'revoked'
         when i.accepted_at is not null then 'accepted'
         when i.expires_at <= now() then 'expired'
         else 'pending' end,
    i.expires_at, i.created_at
  from private.home_invitations i
  where i.home_id = p_home and private.home_role(p_home) = 'OWNER'
  order by i.created_at desc, i.id
  limit 100
$$;

revoke all on function public.list_home_members(uuid), public.list_home_invitations(uuid) from public, anon, authenticated;
grant execute on function public.list_home_members(uuid), public.list_home_invitations(uuid) to authenticated;
commit;
