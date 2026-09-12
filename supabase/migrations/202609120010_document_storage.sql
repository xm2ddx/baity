begin;
-- Supabase owns this schema. No storage.objects rows are deleted via SQL.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('bayti-private','bayti-private',false,20971520,array['image/jpeg','image/png','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

-- A restrictive policy also denies a future broad permissive policy created for
-- an unrelated bucket. Privileged gateway/worker keys are server-only.
create policy bayti_no_direct_content on storage.objects as restrictive for all to anon,authenticated
  using(bucket_id<>'bayti-private') with check(bucket_id<>'bayti-private');

create function public.list_warranty_evidence(p_home uuid,p_warranty uuid)
returns table(document_id uuid,title text,locator text)
language sql stable security definer set search_path='' as $$
  select d.id,d.title,e.locator from public.warranties w
  join public.evidence_sources e on e.id=w.provenance_id
  join public.documents d on d.id=e.document_id
  where w.home_id=p_home and w.id=p_warranty
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER') and private.can_read_document(d.id) and d.state='ready'
$$;
revoke all on function public.list_warranty_evidence(uuid,uuid) from public,anon;
grant execute on function public.list_warranty_evidence(uuid,uuid) to authenticated;
commit;
