-- تراجع 0141: يعيد v2_trade_post/v2_trade_buy/v2_aid_send الأصلية، ويزيل الأعلام والمساعدات والرسائل. صارم: أي فشل يُلغي المعاملة.
-- v2_guard_flow (سجل إلحاقي) تبقى عمدًا: إعادة التطبيق تستأنف السقوف دون «تصفير» تاريخ التدفقات. إزالتها يدويًا بقرار المالك.
begin;
drop function if exists public.v2_trade_post(text,bigint,bigint);
drop function if exists public.v2_trade_buy(bigint);
drop function if exists public.v2_aid_send(uuid,text,bigint);
do $$ begin
  if to_regprocedure('public.v2_trade_post_core(text,bigint,bigint)') is null or to_regprocedure('public.v2_trade_buy_core(bigint)') is null or to_regprocedure('public.v2_aid_send_core(uuid,text,bigint)') is null
  then raise exception 'rollback_0141: core function missing'; end if;
  alter function public.v2_trade_post_core(text,bigint,bigint) rename to v2_trade_post;
  alter function public.v2_trade_buy_core(bigint) rename to v2_trade_buy;
  alter function public.v2_aid_send_core(uuid,text,bigint) rename to v2_aid_send;
end $$;
revoke all on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) from public, anon;
grant execute on function public.v2_trade_post(text,bigint,bigint), public.v2_trade_buy(bigint), public.v2_aid_send(uuid,text,bigint) to authenticated, service_role;
drop function if exists public.v2_econ_cancel_open_offers(text,boolean);
drop function if exists public.v2_guard_price_ok(text,bigint,bigint);
drop function if exists public.v2_guard_ref_price(text);
drop function if exists public.v2_guard_locked_iron(uuid);
drop function if exists public.v2_guard_relay(uuid,numeric);
drop function if exists public.v2_guard_taint(uuid);
drop function if exists public.v2_guard_cap(uuid,numeric);
drop function if exists public.v2_guard_lock(uuid,uuid);
drop function if exists public.v2_guard_young(uuid);
drop function if exists public.v2_guard_ref(text);
drop table if exists public.v2_guard_msgs;
-- v2_guard_flow_ro (دالة المشغّل الإلحاقي) تبقى مع الجدول.
delete from public.game_settings where key like 'v2.guard\_%' and key not like 'v2.guard\_ally\_cooldown%';  -- أعلام التبريد تخص 0140
delete from public.game_settings where key = 'v2.young_days' and to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null;
commit;
