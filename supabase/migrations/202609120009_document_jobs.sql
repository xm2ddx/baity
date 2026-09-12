begin;
create function private.queue_document_purge(p_document uuid) returns void
language plpgsql set search_path='' as $$
declare d public.documents; generation bigint;
begin
  select * into d from public.documents where id=p_document for update;
  if not found then return; end if;
  select deletion_generation into generation from public.homes where id=d.home_id;
  update public.documents set state='deleting',revision=revision+1 where id=d.id and state<>'deleting';
  update private.upload_intents set state='cancelled' where document_id=d.id;
  delete from private.member_resource_scopes where document_id=d.id;
  -- Invalidates any scan lease: an old report can no longer mark ready.
  update private.outbox_jobs set state='complete',lease_token=null where document_id=d.id and kind='scan_document';
  insert into private.outbox_jobs(home_id,document_id,kind,generation)
    values(d.home_id,d.id,'purge_document',generation) on conflict(document_id,kind) do nothing;
end $$;
revoke all on function private.queue_document_purge(uuid) from public,anon,authenticated;

create function public.delete_document(p_home uuid,p_document uuid,p_revision bigint) returns void
language plpgsql security definer set search_path='' as $$
declare d public.documents;
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN']);
  select * into d from public.documents where id=p_document and home_id=p_home for update;
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  if d.state='deleting' then return; end if;
  if p_revision is distinct from d.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  perform private.queue_document_purge(d.id);
  perform private.audit('document_deletion_requested',p_home,d.id);
end $$;

-- Called by a scheduler. Scan outages never become clean; expired reservations
-- and documents of deleting homes are queued for a storage sweep instead.
create function public.sweep_document_jobs() returns integer
language plpgsql security definer set search_path='' as $$
declare item record; total integer:=0;
begin
  for item in select d.id,d.home_id from public.documents d join public.homes h on h.id=d.home_id
    where d.state<>'deleting' and (h.lifecycle='deleting' or exists(select 1 from private.upload_intents i
      where i.document_id=d.id and i.state in ('reserved','receiving') and i.expires_at<=now()))
    order by d.home_id,d.id limit 100
  loop
    perform 1 from public.homes where id=item.home_id for update;
    perform private.queue_document_purge(item.id); total:=total+1;
  end loop;
  return total;
end $$;

create function public.lease_document_job(p_kind text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare candidate record; j private.outbox_jobs; d public.documents; h public.homes;
begin
  if p_kind not in ('scan_document','purge_document') then raise exception using errcode='22023',message='invalid_input'; end if;
  for candidate in select id,home_id from private.outbox_jobs
    where kind=p_kind and (state='queued' or (state='leased' and leased_until<=now()))
    order by created_at,id limit 100
  loop
    select * into h from public.homes where id=candidate.home_id for update;
    select * into j from private.outbox_jobs where id=candidate.id for update skip locked;
    if not found or j.state='complete' or (j.state='leased' and j.leased_until>now()) then continue; end if;
    select * into d from public.documents where id=j.document_id;
    if p_kind='scan_document' then
      if h.lifecycle<>'active' or h.deletion_generation<>j.generation or d.state not in ('quarantined','scanning') then continue; end if;
      update public.documents set state='scanning' where id=d.id;
    else
      if d.state<>'deleting' then continue; end if;
      -- The broker has a bounded ingress timeout. Wait beyond every issued
      -- reservation plus a two-minute drain window before proving absence.
      if exists(select 1 from private.upload_intents where document_id=d.id and expires_at+interval '2 minutes'>now()) then continue; end if;
    end if;
    update private.outbox_jobs set state='leased',lease_token=gen_random_uuid(),
      leased_until=now()+interval '1 minute',attempts=attempts+1 where id=j.id returning * into j;
    return jsonb_build_object('job',j.id,'lease',j.lease_token,'kind',j.kind,'document',d.id,
      'bucket',d.bucket,'key',d.object_key,'bytes',d.byte_size,'sha256',encode(d.sha256,'hex'));
  end loop;
  return null;
end $$;

-- This is an attestation boundary, not a scanner. Only a trusted worker that
-- decoded and scanned these exact bytes may call it. Client roles have no grant.
create function public.complete_document_scan(p_job uuid,p_lease uuid,p_verdict text,
  p_mime text,p_hash text,p_bytes bigint,p_pages integer,p_width integer,p_height integer) returns void
language plpgsql security definer set search_path='' as $$
declare j private.outbox_jobs; d public.documents; h public.homes;
begin
  select * into j from private.outbox_jobs where id=p_job;
  select * into h from public.homes where id=j.home_id for update;
  select * into j from private.outbox_jobs where id=p_job for update;
  if j.id is null or j.kind<>'scan_document' or j.state<>'leased' or j.lease_token is distinct from p_lease
    or j.leased_until<=now() or h.lifecycle<>'active' or h.deletion_generation<>j.generation
  then raise exception using errcode='42501',message='stale_job'; end if;
  select * into d from public.documents where id=j.document_id for update;
  if d.state<>'scanning' then raise exception using errcode='42501',message='stale_job'; end if;
  if p_verdict is null or p_verdict not in ('clean','rejected') then raise exception using errcode='22023',message='invalid_scan'; end if;
  if p_verdict='clean' then
    if p_mime is null or p_mime not in ('image/jpeg','image/png','application/pdf')
      or p_hash is distinct from encode(d.sha256,'hex') or p_bytes is distinct from d.byte_size
      or p_pages is null or p_pages not between 1 and 100
      or (p_mime<>'application/pdf' and (p_bytes>15728640 or p_pages<>1
        or p_width is null or p_height is null or p_width not between 1 and 12000
        or p_height not between 1 and 12000 or p_width::bigint*p_height>24000000))
    then raise exception using errcode='22023',message='invalid_scan'; end if;
    update public.documents set state='ready',detected_mime=p_mime,page_count=p_pages,
      original_preserved=true,revision=revision+1 where id=d.id;
  else
    update public.documents set state='rejected',revision=revision+1 where id=d.id;
  end if;
  update private.outbox_jobs set state='complete',lease_token=null where id=j.id;
  insert into private.audit_events(home_id,event_code,resource_id) values(d.home_id,'document_scan_completed',d.id);
end $$;

create function public.complete_document_purge(p_job uuid,p_lease uuid) returns void
language plpgsql security definer set search_path='' as $$
declare j private.outbox_jobs;
begin
  select * into j from private.outbox_jobs where id=p_job;
  perform 1 from public.homes where id=j.home_id for update;
  select * into j from private.outbox_jobs where id=p_job for update;
  if j.id is null or j.kind<>'purge_document' or j.state<>'leased' or j.lease_token is distinct from p_lease or j.leased_until<=now()
    or not exists(select 1 from public.documents where id=j.document_id and state='deleting')
  then raise exception using errcode='42501',message='stale_job'; end if;
  -- Called only AFTER Storage API deletion and a successful absence check.
  update public.warranties set provenance_id=null,verified_status='unverified',verified_by=null,verified_at=null,revision=revision+1
    where provenance_id in (select id from public.evidence_sources where document_id=j.document_id);
  update public.assets set provenance_id=null,revision=revision+1
    where provenance_id in (select id from public.evidence_sources where document_id=j.document_id);
  update public.asset_identifiers set provenance_id=null
    where provenance_id in (select id from public.evidence_sources where document_id=j.document_id);
  delete from public.evidence_sources where document_id=j.document_id;
  delete from public.documents where id=j.document_id;
  insert into private.audit_events(home_id,event_code,resource_id) values(j.home_id,'document_purged',j.document_id);
end $$;

create or replace function public.finish_empty_home_deletion(p_job uuid) returns void
language plpgsql security definer set search_path='' as $$
declare j private.deletion_jobs;
begin
  select * into j from private.deletion_jobs where id=p_job;
  if j.id is null then raise exception 'not_found'; end if;
  perform 1 from public.homes where id=j.home_id for update;
  select * into j from private.deletion_jobs where id=p_job for update;
  if j.state='complete' then return; end if;
  if exists(select 1 from public.documents where home_id=j.home_id) then raise exception 'storage_purge_required'; end if;
  delete from public.homes where id=j.home_id and lifecycle='deleting' and deletion_generation=j.generation;
  if not found then raise exception 'generation_conflict'; end if;
  update private.deletion_jobs set state='complete',completed_at=now() where id=p_job;
  insert into private.audit_events(home_id,event_code,resource_id) values(j.home_id,'home_deleted',j.home_id);
end $$;

create function public.attach_warranty_evidence(p_home uuid,p_warranty uuid,p_document uuid,
  p_locator text,p_revision bigint,p_key uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare w public.warranties; result uuid; actor uuid; request bytea; receipt private.operation_receipts;
begin
  perform private.lock_home(p_home,array['OWNER','ADMIN','MEMBER']); actor:=private.current_actor();
  if not private.can_read_document(p_document) or not exists(select 1 from public.documents where id=p_document and home_id=p_home and state='ready')
  then raise exception using errcode='42501',message='not_found'; end if;
  if p_key is null then raise exception using errcode='22023',message='invalid_input'; end if;
  request:=sha256(convert_to(jsonb_build_array(p_home,p_warranty,p_document,p_locator,p_revision)::text,'UTF8'));
  select * into receipt from private.operation_receipts where actor_id=actor and operation='attach_warranty_evidence' and key=p_key;
  if found then
    if receipt.request_hash<>request then raise exception using errcode='22023',message='idempotency_conflict'; end if;
    return receipt.result_id;
  end if;
  select * into w from public.warranties where id=p_warranty and home_id=p_home for update;
  if not found then raise exception using errcode='42501',message='not_found'; end if;
  if p_revision is distinct from w.revision then raise exception using errcode='40001',message='revision_conflict'; end if;
  insert into public.evidence_sources(home_id,document_id,locator,created_by)
    values(p_home,p_document,nullif(btrim(p_locator),''),actor) returning id into result;
  insert into public.document_links(home_id,document_id,warranty_id) values(p_home,p_document,p_warranty) on conflict do nothing;
  -- A user-linked document is provenance, never manufacturer verification.
  update public.warranties set provenance_id=result,revision=revision+1,updated_at=now(),updated_by=actor where id=w.id;
  insert into private.operation_receipts values(actor,'attach_warranty_evidence',p_key,request,result,now());
  perform private.audit('warranty_evidence_attached',p_home,w.id);
  return result;
end $$;

create function private.invalidate_changed_warranty_evidence() returns trigger
language plpgsql set search_path='' as $$
begin
  if row(new.provider,new.coverage_scope,new.term_kind,new.start_date,new.end_date,new.coverage_notes,new.claim_contact)
    is distinct from row(old.provider,old.coverage_scope,old.term_kind,old.start_date,old.end_date,old.coverage_notes,old.claim_contact)
  then new.provenance_id:=null; end if;
  return new;
end $$;
revoke all on function private.invalidate_changed_warranty_evidence() from public,anon,authenticated;
create trigger warranty_changed_evidence before update on public.warranties
  for each row execute function private.invalidate_changed_warranty_evidence();

revoke all on function public.delete_document(uuid,uuid,bigint),public.attach_warranty_evidence(uuid,uuid,uuid,text,bigint,uuid) from public,anon;
grant execute on function public.delete_document(uuid,uuid,bigint),public.attach_warranty_evidence(uuid,uuid,uuid,text,bigint,uuid) to authenticated;
revoke all on function public.sweep_document_jobs(),public.lease_document_job(text),
 public.complete_document_scan(uuid,uuid,text,text,text,bigint,integer,integer,integer),public.complete_document_purge(uuid,uuid) from public,anon,authenticated;
grant execute on function public.sweep_document_jobs(),public.lease_document_job(text),
 public.complete_document_scan(uuid,uuid,text,text,text,bigint,integer,integer,integer),public.complete_document_purge(uuid,uuid) to service_role;
commit;
