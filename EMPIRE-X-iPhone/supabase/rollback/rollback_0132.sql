begin;
update public.game_settings set value='2880' where key='v2.speedup_daily_max_min';
update public.v2_shop_defs set enabled=false where code in ('advisor_30','skin_gold','season_pass_1','offer_season_1');
drop function if exists public.v2_purchase_restore(); drop function if exists public.v2_advisor_report();
commit;
-- الدوال المعدّلة (v2_shop_list/v2_purchase_start/v2_purchase_confirm) تعود بإعادة تشغيل تعريفاتها من 0114/0121؛ الجداول تبقى (لا حذف بيانات)
