begin;
create function public.begin_home_reauth(p_home uuid,p_operation text,p_target uuid default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['OWNER']); result uuid;
begin
  if p_operation is null or p_operation not in ('delete_home','transfer_home') then raise exception using errcode='22023',message='invalid_operation'; end if;
  if p_operation='transfer_home' and not exists(select 1 from public.home_members where home_id=p_home and user_id=p_target)
  then raise exception using errcode='42501',message='invalid_target'; end if;
  if (select count(*) from private.reauth_challenges where actor_id=auth.uid() and issued_at>now()-interval '1 hour')>=10
  then raise exception using errcode='22023',message='reauth_limit'; end if;
  insert into private.reauth_challenges(actor_id,session_id,home_id,operation,target_user_id)
  values(auth.uid(),(auth.jwt()->>'session_id')::uuid,p_home,p_operation,p_target) returning id into result;
  return result;
end $$;

-- Only the Edge verifier may attest that a fresh provider OTP was verified.
create function public.attest_home_reauth(p_actor uuid,p_session uuid,p_challenge uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  update private.reauth_challenges c set verified_at=now()
  where c.id=p_challenge and c.actor_id=p_actor and c.session_id=p_session
    and c.expires_at>now() and c.consumed_at is null
    and exists(select 1 from auth.sessions s where s.id=p_session and s.user_id=p_actor)
    and not exists(select 1 from private.revoked_sessions r where r.session_id=p_session)
    and exists(select 1 from public.profiles p where p.id=p_actor and p.status='active')
    and exists(select 1 from public.homes h where h.id=c.home_id and h.owner_id=p_actor and h.lifecycle='active');
  if not found then raise exception using errcode='42501',message='invalid_challenge'; end if;
end $$;
create function private.consume_reauth(p_home uuid,p_operation text,p_target uuid,p_challenge uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  update private.reauth_challenges set consumed_at=now()
  where id=p_challenge and home_id=p_home and operation=p_operation
    and target_user_id is not distinct from p_target
    and actor_id=private.current_actor() and session_id=(auth.jwt()->>'session_id')::uuid
    and expires_at>now() and verified_at is not null and consumed_at is null;
  if not found then raise exception using errcode='42501',message='reauth_required'; end if;
end $$;
create function public.delete_home(p_home uuid,p_challenge uuid,p_revision bigint) returns uuid
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['OWNER']); result uuid;
begin
  if p_revision is distinct from h.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  perform private.consume_reauth(p_home,'delete_home',null,p_challenge);
  update public.homes set lifecycle='deleting',deletion_generation=deletion_generation+1,revision=revision+1,updated_at=now() where id=p_home;
  update private.home_invitations set revoked_at=now() where home_id=p_home;
  delete from public.home_members where home_id=p_home;
  delete from private.ownership_acceptances where home_id=p_home;
  insert into private.deletion_jobs(home_id,generation) values(p_home,h.deletion_generation+1) returning id into result;
  perform private.audit('home_deletion_requested',p_home,result); return result;
end $$;
create function public.accept_ownership(p_home uuid,p_revision bigint) returns void
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['ADMIN','MEMBER','VIEWER']);
begin
  if p_revision is distinct from h.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  insert into private.ownership_acceptances(home_id,user_id,owner_id,revision)
  values(p_home,auth.uid(),h.owner_id,h.revision)
  on conflict(home_id,user_id) do update set owner_id=excluded.owner_id,revision=excluded.revision,expires_at=now()+interval '1 hour';
  perform private.audit('ownership_accepted',p_home,auth.uid());
end $$;
create function public.transfer_home(p_home uuid,p_target uuid,p_challenge uuid,p_revision bigint) returns void
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['OWNER']);
begin
  if p_revision is distinct from h.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  if not exists(select 1 from private.ownership_acceptances a
    join public.home_members m on m.home_id=a.home_id and m.user_id=a.user_id
    join public.profiles p on p.id=a.user_id and p.status='active'
    where a.home_id=p_home and a.user_id=p_target and a.owner_id=h.owner_id and a.revision=h.revision and a.expires_at>now())
  then raise exception using errcode='42501',message='acceptance_required'; end if;
  perform private.consume_reauth(p_home,'transfer_home',p_target,p_challenge);
  delete from public.home_members where home_id=p_home and user_id=p_target;
  update public.homes set owner_id=p_target,revision=revision+1,updated_at=now() where id=p_home;
  -- The previous owner loses access; retaining ADMIN requires a new explicit invitation.
  delete from private.ownership_acceptances where home_id=p_home;
  update private.home_invitations set revoked_at=now() where home_id=p_home and accepted_at is null;
  perform private.audit('ownership_transferred',p_home,p_target);
end $$;
create function public.finish_empty_home_deletion(p_job uuid) returns void
language plpgsql security definer set search_path='' as $$
declare j private.deletion_jobs;
begin
  -- Adding the document schema disables this phase-2-only finalizer automatically.
  if to_regclass('public.documents') is not null then raise exception 'storage_purge_required'; end if;
  select * into j from private.deletion_jobs where id=p_job for update;
  if j.id is null then raise exception 'not_found'; end if;
  if j.state='complete' then return; end if;
  delete from public.homes where id=j.home_id and lifecycle='deleting' and deletion_generation=j.generation;
  if not found then raise exception 'generation_conflict'; end if;
  update private.deletion_jobs set state='complete',completed_at=now() where id=p_job;
  insert into private.audit_events(home_id,event_code,resource_id) values(j.home_id,'home_deleted',j.home_id);
end $$;
revoke all on function private.consume_reauth(uuid,text,uuid,uuid) from public,anon,authenticated;
revoke all on function public.begin_home_reauth(uuid,text,uuid),public.attest_home_reauth(uuid,uuid,uuid),
  public.delete_home(uuid,uuid,bigint),public.accept_ownership(uuid,bigint),public.transfer_home(uuid,uuid,uuid,bigint),
  public.finish_empty_home_deletion(uuid) from public,anon,authenticated;
grant execute on function public.begin_home_reauth(uuid,text,uuid),public.delete_home(uuid,uuid,bigint),
  public.accept_ownership(uuid,bigint),public.transfer_home(uuid,uuid,uuid,bigint) to authenticated;
grant execute on function public.attest_home_reauth(uuid,uuid,uuid),public.finish_empty_home_deletion(uuid) to service_role;
commit;
