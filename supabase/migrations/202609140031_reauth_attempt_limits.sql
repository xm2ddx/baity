begin;
-- Code sends and guesses per re-authentication challenge.
--
-- The provider's own OTP limits are keyed on the caller's address, and every
-- send and verification reaches Auth from the Edge runtime, so those limits
-- cannot tell one user from another: an attacker could spend them for everyone,
-- or guess a six-digit code faster than intended. The count lives with the
-- challenge instead, and the Edge verifier asks before every send and guess.
alter table private.reauth_challenges
  add column code_requests smallint not null default 0 check (code_requests >= 0),
  add column code_attempts smallint not null default 0 check (code_attempts >= 0);

create function public.note_reauth_step(p_actor uuid, p_session uuid, p_challenge uuid, p_step text)
returns boolean language plpgsql security definer set search_path='' as $$
declare allowed boolean;
begin
  if p_step is null or p_step not in ('request', 'verify') then
    raise exception using errcode='22023', message='invalid_step';
  end if;
  update private.reauth_challenges c
     set code_requests = c.code_requests + case when p_step = 'request' then 1 else 0 end,
         code_attempts = c.code_attempts + case when p_step = 'verify' then 1 else 0 end
   where c.id = p_challenge and c.actor_id = p_actor and c.session_id = p_session
     and c.expires_at > now() and c.consumed_at is null and c.verified_at is null
     and case when p_step = 'request' then c.code_requests < 3 else c.code_attempts < 5 end
  returning true into allowed;
  return coalesce(allowed, false);
end $$;

revoke all on function public.note_reauth_step(uuid, uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.note_reauth_step(uuid, uuid, uuid, text) to service_role;
commit;
