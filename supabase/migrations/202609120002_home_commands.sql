begin;
create function public.list_my_homes() returns table(id uuid,name text,role text,revision bigint,tenure text)
language sql stable security definer set search_path='' as $$
  select h.id,h.name,private.home_role(h.id),h.revision,
    case when private.home_role(h.id)<>'VIEWER' then h.tenure else null end
  from public.homes h where private.home_role(h.id) is not null order by h.created_at,h.id limit 100
$$;
create function public.create_home(p_name text,p_tenure text,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); result uuid; request bytea;
begin
  if p_key is null or p_name is null or p_tenure is null then raise exception using errcode='22023',message='invalid_input'; end if;
  request:=sha256(convert_to(jsonb_build_array(btrim(p_name),p_tenure)::text,'UTF8'));
  select result_id into result from private.operation_receipts where actor_id=actor and operation='create_home' and key=p_key and request_hash=request;
  if found then
    if private.home_role(result) is distinct from 'OWNER' then raise exception using errcode='42501',message='not_found'; end if;
    return result;
  end if;
  if exists(select 1 from private.operation_receipts where actor_id=actor and operation='create_home' and key=p_key)
  then raise exception using errcode='22023',message='idempotency_conflict'; end if;
  if (select count(*) from public.homes where owner_id=actor)>=10
  then raise exception using errcode='22023',message='home_limit'; end if;
  insert into public.homes(owner_id,name,tenure) values(actor,btrim(p_name),p_tenure) returning id into result;
  insert into private.operation_receipts values(actor,'create_home',p_key,request,result,now());
  perform private.audit('home_created',result,result);
  return result;
end $$;
create function public.rename_home(p_home uuid,p_name text,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['OWNER','ADMIN']);
begin
  if p_revision is distinct from h.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  update public.homes set name=btrim(p_name),revision=revision+1,updated_at=now() where id=p_home returning revision into p_revision;
  perform private.audit('home_renamed',p_home,p_home); return p_revision;
end $$;
create function public.invite_home_member(p_home uuid,p_email text,p_role text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare h public.homes:=private.lock_home(p_home,array['OWNER']); token text; invitation uuid;
begin
  if p_email is null or p_email!~'^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or p_role is null
    or p_role not in ('ADMIN','MEMBER','VIEWER') then raise exception using errcode='22023',message='invalid_input'; end if;
  if (select count(*) from private.home_invitations where home_id=p_home and created_at>now()-interval '1 day')>=20
  then raise exception using errcode='22023',message='invite_limit'; end if;
  token:=encode(sha256(convert_to(gen_random_uuid()::text||gen_random_uuid()::text||gen_random_uuid()::text,'UTF8')),'hex');
  insert into private.home_invitations(home_id,invited_email,token_digest,role,invited_by)
  values(p_home,lower(btrim(p_email)),sha256(convert_to(token,'UTF8')),p_role,auth.uid()) returning id into invitation;
  perform private.audit('member_invited',p_home,invitation);
  -- Delivery is explicitly performed by the owner, not automatic email.
  return jsonb_build_object('invitation_id',invitation,'token',token);
end $$;
create function public.accept_home_invitation(p_token text) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.require_actor(); invitation private.home_invitations; email text; hid uuid;
begin
  if p_token is null or p_token!~'^[0-9a-f]{64}$' then raise exception using errcode='42501',message='invalid_invitation'; end if;
  select home_id into hid from private.home_invitations where token_digest=sha256(convert_to(p_token,'UTF8'));
  -- Every membership mutation takes the same home lock before the invitation lock.
  perform 1 from public.homes where id=hid and lifecycle='active' for update;
  if not found then raise exception using errcode='42501',message='invalid_invitation'; end if;
  select * into invitation from private.home_invitations where token_digest=sha256(convert_to(p_token,'UTF8')) for update;
  select lower(u.email) into email from auth.users u where u.id=actor and u.email_confirmed_at is not null;
  if invitation.id is null or invitation.expires_at<=now() or invitation.revoked_at is not null or invitation.accepted_at is not null
    or email is distinct from invitation.invited_email
    or exists(select 1 from public.homes where id=hid and owner_id=actor)
    or exists(select 1 from public.home_members where home_id=hid and user_id=actor)
  then raise exception using errcode='42501',message='invalid_invitation'; end if;
  insert into public.home_members(home_id,user_id,role) values(hid,actor,invitation.role);
  update private.home_invitations set accepted_at=now() where id=invitation.id;
  perform private.audit('invitation_accepted',hid,invitation.id); return hid;
end $$;
create function public.revoke_home_invitation(p_home uuid,p_invitation uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home,array['OWNER']);
  update private.home_invitations set revoked_at=now() where id=p_invitation and home_id=p_home;
  perform private.audit('invitation_revoked',p_home,p_invitation);
end $$;
create function public.revoke_home_member(p_home uuid,p_user uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform private.lock_home(p_home,array['OWNER']);
  delete from public.home_members where home_id=p_home and user_id=p_user;
  delete from private.ownership_acceptances where home_id=p_home and user_id=p_user;
  -- An unaccepted invitation must not restore access after the revoke.
  update private.home_invitations set revoked_at=now() where home_id=p_home and invited_email=(select lower(email) from auth.users where id=p_user);
  perform private.audit('member_revoked',p_home,p_user);
end $$;
create function public.revoke_current_session() returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.require_actor();
begin
  insert into private.revoked_sessions(session_id,user_id) values((auth.jwt()->>'session_id')::uuid,actor) on conflict do nothing;
  perform private.audit('session_revoked',null,null);
end $$;
revoke all on function public.list_my_homes(),public.create_home(text,text,uuid),public.rename_home(uuid,text,bigint),
  public.invite_home_member(uuid,text,text),public.accept_home_invitation(text),public.revoke_home_invitation(uuid,uuid),
  public.revoke_home_member(uuid,uuid),public.revoke_current_session() from public,anon;
grant execute on function public.list_my_homes(),public.create_home(text,text,uuid),public.rename_home(uuid,text,bigint),
  public.invite_home_member(uuid,text,text),public.accept_home_invitation(text),public.revoke_home_invitation(uuid,uuid),
  public.revoke_home_member(uuid,uuid),public.revoke_current_session() to authenticated;
commit;
