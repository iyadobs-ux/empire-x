-- rollback 0108: يحذف المتجر/الإدارة v2 (جداول جديدة). السجلات المالية التجريبية تُحفظ قبل التراجع عبر تصدير v2_purchases.
begin;
drop function if exists public.v2_admin_servers(), public.v2_admin_players(text), public.v2_admin_analytics(), public.v2_admin_refund(bigint,text), public.v2_admin_shop_set(text,numeric,boolean,text), public.v2_admin_event_state(bigint,text,text),
  public.v2_admin_event_save(bigint,text,text,text,text,timestamptz,timestamptz,text,numeric,uuid,text), public.v2_admin_setting_set(text,numeric,text), public.v2_gems_speedup(int), public.v2_purchase_confirm(bigint,text), public.v2_purchase_start(text,text), public.v2_shop_list();
drop table if exists public.v2_subs, public.v2_purchases, public.v2_shop_defs;
update public.game_settings set value = '90'::jsonb where key = 'v2.season_days' and value = '30'::jsonb;
delete from public.game_settings where key in ('v2.sandbox_payments','v2.real_payments','v2.spend_cap_sar_daily','v2.vip_prod_bonus','v2.royal_prod_bonus','v2.royal_tax_bonus');
commit;
