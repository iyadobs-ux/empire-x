-- تراجع 0121 (الدوال القديمة للمتجر/المواسم تبقى من 0108/0120؛ أعد تطبيقها عند الحاجة من ملفاتها).
begin;
drop function if exists public.v2_admin_settings_list(), public.v2_admin_setting_put(text,numeric,text), public.v2_purchase_history();
drop table if exists public.v2_setting_bounds, public.v2_season_closed;
drop trigger if exists v2_sp_bridge_t on public.empires; drop function if exists public.v2_sp_bridge();
delete from public.server_players sp using public.empires e where sp.country_id = 'v2_' || replace(e.id::text, '-', '') and sp.user_id = e.user_id and sp.server_id = e.server_id;
delete from public.game_settings where key in ('v2.season_min_empires','v2.spend_cap_sar_monthly','v2.sub_max_days');
commit;
