-- rollback 0102: يعيد الدالة إلى تعريف 0100 (إنهاء يدوي دون شرط جاهزية)
create or replace function public.v2_end_protection_early(p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'prot_end' and key = p_idem;
  if found then return out; end if;
  update empire_state set protection_state = 'ended', protection_ended_reason = 'player' where empire_id = eid and protection_state in ('active','expiring');
  insert into audit_log (actor, action, detail) values (uid, 'v2.protection_end_early', jsonb_build_object('empire', eid));
  out := jsonb_build_object('ok', true);
  insert into v2_idem values (uid, 'prot_end', p_idem, out);
  return out;
end $$;
