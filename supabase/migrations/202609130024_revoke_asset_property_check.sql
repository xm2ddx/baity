-- Found by querying pg_proc for functions executable by PUBLIC: this helper was
-- created in 0005 without a revoke, so it kept PostgreSQL's default grant.
--
-- It was not reachable in practice — anon has no usage on the private schema,
-- and private is not exposed through the API — but "not reachable today" is
-- not the rule. Every function carries an explicit revoke.
--
-- Its only caller is create_asset/update_asset, which run as security definer,
-- so they execute it as the owner and are unaffected by this revoke.
begin;
revoke all on function private.assert_asset_properties(text, jsonb)
  from public, anon, authenticated;
commit;
