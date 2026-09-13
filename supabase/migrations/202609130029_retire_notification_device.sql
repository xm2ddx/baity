-- 6i: the FCM sender retires a device token that FCM reports as UNREGISTERED.
-- Only for the recipient of the attempt being sent, under its live lease, so a
-- leaked service call cannot switch off arbitrary devices.
begin;
create function public.retire_notification_device(p_id uuid,p_lease uuid,p_device uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare n public.notifications; home uuid;
begin
  -- Same lock order as resolve_notification_devices: home, then notification.
  select home_id into home from public.notifications where id=p_id;
  perform 1 from public.homes where id=home for update;
  select * into n from public.notifications where id=p_id for update;
  if not found or n.state<>'sending' or n.lease_token is distinct from p_lease or n.leased_until<=now() then
    return false;
  end if;
  update private.device_tokens set revoked_at=coalesce(revoked_at,now()),encrypted_token=null,token_hash=null
    where id=p_device and user_id=n.recipient_id;
  return found;
end $$;
revoke all on function public.retire_notification_device(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.retire_notification_device(uuid,uuid,uuid) to service_role;
commit;
