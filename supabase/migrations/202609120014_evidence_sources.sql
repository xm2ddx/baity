-- Phase 5a follow-up: let a client obtain an evidence source id.
--
-- `save_maintenance_plan` requires one for a manufacturer recommendation, and
-- `attach_warranty_evidence` was the only producer — it creates evidence for a
-- warranty. Without these two commands the honest origin is unusable, which
-- pushes a user toward labelling a guess as a manufacturer instruction (§7).
--
-- Creating a source proves nothing by itself: it records that this user pointed
-- at this document. Verification by a manufacturer remains out of reach until a
-- real source of truth exists.
begin;

create function public.create_evidence_source(p_home uuid, p_document uuid, p_locator text, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea; receipt private.operation_receipts;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null then raise exception using errcode='22023', message='invalid_input'; end if;
  if p_locator is not null and char_length(btrim(p_locator)) > 200
  then raise exception using errcode='22023', message='invalid_input'; end if;
  -- Only a cleared document the caller may already read can become a source.
  if not private.can_read_document(p_document)
     or not exists(select 1 from public.documents
       where id = p_document and home_id = p_home and state = 'ready')
  then raise exception using errcode='42501', message='not_found'; end if;
  request := sha256(convert_to(jsonb_build_array(p_home, p_document, btrim(p_locator))::text,'UTF8'));
  select * into receipt from private.operation_receipts
    where actor_id = actor and operation = 'create_evidence_source' and key = p_key;
  if found then
    if receipt.request_hash <> request then
      raise exception using errcode='22023', message='idempotency_conflict';
    end if;
    return receipt.result_id;
  end if;
  if (select count(*) from public.evidence_sources where home_id = p_home) >= 2000
  then raise exception using errcode='22023', message='evidence_limit'; end if;
  insert into public.evidence_sources(home_id, document_id, locator, created_by)
  values(p_home, p_document, nullif(btrim(p_locator), ''), actor) returning id into result;
  insert into private.operation_receipts values(actor,'create_evidence_source',p_key,request,result,now());
  perform private.audit('evidence_source_created', p_home, result);
  return result;
end $$;

-- Readability follows the document, not the source row: a source pointing at a
-- document the caller may not open is not listed for them.
create function public.list_home_evidence(p_home uuid)
returns table(id uuid, document_id uuid, title text, locator text)
language sql stable security definer set search_path='' as $$
  select e.id, e.document_id, d.title, e.locator
  from public.evidence_sources e
  join public.documents d on d.id = e.document_id and d.home_id = e.home_id
  where e.home_id = p_home
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
    and private.can_read_document(d.id)
    and d.state = 'ready'
  order by d.title, e.id
  limit 200
$$;

revoke all on function public.create_evidence_source(uuid,uuid,text,uuid),
  public.list_home_evidence(uuid) from public, anon;
grant execute on function public.create_evidence_source(uuid,uuid,text,uuid),
  public.list_home_evidence(uuid) to authenticated;
commit;
