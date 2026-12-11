-- 0102: الإنهاء اليدوي لحماية المبتدئين مسموح فقط بعد تحقق شروط الجاهزية (قصر≥need_hq وقوة≥need_power وإكمال البداية).
-- Staging فقط. يحافظ على التوقيع والصلاحيات والمفتاح الفريد (idempotency).
create or replace function public.v2_end_protection_early(p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); out jsonb; s record;
begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into out from v2_idem where user_id = uid and fn = 'prot_end' and key = p_idem;
  if found then return out; end if;
  select hq_level, power, ftue_completed_at, protection_state into s from empire_state where empire_id = eid;
  if s.protection_state not in ('active','expiring') then raise exception 'PROTECTION_NOT_ACTIVE'; end if;
  if s.hq_level < v2_num('v2.protection_hq', 8) or s.power < v2_num('v2.protection_power', 10000) or s.ftue_completed_at is null then
    raise exception 'PROTECTION_NOT_READY';
  end if;
  update empire_state set protection_state = 'ended', protection_ended_reason = 'player' where empire_id = eid and protection_state in ('active','expiring');
  insert into audit_log (actor, action, detail) values (uid, 'v2.protection_end_early', jsonb_build_object('empire', eid));
  out := jsonb_build_object('ok', true);
  insert into v2_idem values (uid, 'prot_end', p_idem, out);
  return out;
end $$;
