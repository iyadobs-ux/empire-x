-- تراجع 0140: يعيد v2_attack الأصلية (0131) وv2_settle_at (0126) ويزيل الأعلام والحالة. صارم: أي فشل يُلغي المعاملة.
begin;
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
  perform v2_mil_upkeep(p_empire);
  perform v2_secx_settle(p_empire);
  perform v2_treasury_sink(p_empire);
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
drop trigger if exists v2_ally_history_trg on public.v2_alliance_members;
drop function if exists public.v2_ally_history_trg();
drop function if exists public.v2_ally_cooldown(uuid,uuid);
drop function if exists public.v2_econ_settle(uuid);
drop function if exists public.v2_econ_defeats_recent(uuid);
drop function if exists public.v2_attack(uuid,jsonb,text);
do $$ begin
  if to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then raise exception 'rollback_0140: v2_attack_core missing'; end if;
  alter function public.v2_attack_core(uuid,jsonb,text) rename to v2_attack;
end $$;
revoke all on function public.v2_attack(uuid,jsonb,text) from public, anon; grant execute on function public.v2_attack(uuid,jsonb,text) to authenticated;
-- v2_ally_history (سجل مغادرة إلحاقي) تبقى أيضًا عمدًا؛ المشغّل يُزال فيتوقف التسجيل حتى إعادة التطبيق.
-- v2_econ_state تبقى عمدًا (محمية بـRLS وبلا صلاحيات): تمنع إعادة منح حزمة البداية بعد تراجع ثم إعادة تطبيق. إزالتها يدويًا فقط بقرار المالك.
delete from public.game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_defeat_cap_n','v2.econ_defeat_cap_h','v2.econ_iron_on','v2.econ_iron_exempt_days','v2.econ_iron_tiers','v2.econ_starter_on','v2.econ_starter_iron','v2.econ_starter_days','v2.econ_young_target_on','v2.guard_ally_cooldown_on','v2.guard_ally_cooldown_h','v2.econ_repeat_cd_on','v2.econ_repeat_cd_h');
-- v2.young_days مشترك مع 0141: يُحذف فقط إن لم يبقَ 0141 مطبّقًا (الافتراضي في الكود 28 على أي حال).
delete from public.game_settings where key = 'v2.young_days' and to_regprocedure('public.v2_guard_young(uuid)') is null;
commit;
