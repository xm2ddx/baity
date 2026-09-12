-- Phase 4c: make an existing link readable.
--
-- `link_document` could attach a document to an asset, but nothing could list
-- what was attached: `document_links` is revoked from every app role, and
-- `list_documents` is home-wide. Without this the app can create a link it can
-- never show, which is how an interface starts lying about what it stored.
--
-- Visibility still comes from `can_read_document` alone, so linking an owner's
-- invoice to a household asset does not reveal it to the household: a MEMBER
-- sees their own documents and documents explicitly scoped to them, nothing more.
begin;

create function public.list_asset_documents(p_home uuid, p_asset uuid)
returns table(id uuid, title text, kind text, state text, byte_size bigint, revision bigint)
language sql stable security definer set search_path='' as $$
  select d.id, d.title, d.kind, d.state, d.byte_size, d.revision
  from public.document_links l
  join public.documents d on d.id = l.document_id and d.home_id = l.home_id
  where l.home_id = p_home and l.asset_id = p_asset
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
    and private.can_read_document(d.id)
  order by d.created_at, d.id
  limit 100
$$;

revoke all on function public.list_asset_documents(uuid, uuid) from public, anon;
grant execute on function public.list_asset_documents(uuid, uuid) to authenticated;
commit;
