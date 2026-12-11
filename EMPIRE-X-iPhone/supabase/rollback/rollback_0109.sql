-- rollback 0109: يحذف جداول الإشارات الجديدة فقط (لا بيانات لاعبين) ويعيد دالتي 0108.
begin;
drop function if exists public.v2_admin_settings(), public.v2_admin_events(), public.v2_admin_shop(), public.v2_admin_players_all(text,boolean), public.v2_admin_flag_resolve(bigint,text,text), public.v2_admin_flags(), public.v2_scan_abuse(), public.v2_device_ping(text);
create or replace function public.v2_admin_analytics() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; tot int; r jsonb; begin
  m := _admin_require('analytics.view'); select count(*) into tot from empires;
  r := jsonb_build_object('empires', tot, 'dau', (select count(*) from empire_state where last_seen_at > now() - interval '24 hours'), 'wau', (select count(*) from empire_state where last_seen_at > now() - interval '7 days'), 'mau', (select count(*) from empire_state where last_seen_at > now() - interval '30 days'),
   'retention_note', 'تقريبي: عودة اللاعب بعد n يوم من التأسيس (آخر ظهور ≥ تأسيس+n)',
   'd1', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '1 day' and s.last_seen_at >= e.created_at + interval '1 day'), 'd1_base', (select count(*) from empires where created_at < now() - interval '1 day'),
   'd7', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '7 days' and s.last_seen_at >= e.created_at + interval '7 days'), 'd7_base', (select count(*) from empires where created_at < now() - interval '7 days'),
   'd30', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '30 days' and s.last_seen_at >= e.created_at + interval '30 days'), 'd30_base', (select count(*) from empires where created_at < now() - interval '30 days'),
   'revenue_sandbox_sar', (select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid'), 'paying', (select count(distinct user_id) from v2_purchases where status = 'paid'),
   'arpu_sandbox', case when tot = 0 then 0 else round((select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid') / tot, 2) end,
   'battles_24h', (select count(*) from v2_battles where at > now() - interval '24 hours'), 'trades_24h', (select count(*) from v2_trade_offers where status = 'sold' and closed_at > now() - interval '24 hours'),
   'alliances', (select count(*) from v2_alliances), 'protected', (select count(*) from empire_state where protection_state in ('active','expiring')), 'ftue_done', (select count(*) from empire_state where ftue_completed_at is not null));
  return r; end $$;
create or replace function public.v2_admin_players(p_q text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; begin m := _admin_require('players.view');
  return coalesce((select jsonb_agg(x) from (select jsonb_build_object('id', e.id, 'name', e.name, 'server', e.server_id, 'style', e.ruler_style, 'hq', s.hq_level, 'power', s.power, 'protection', s.protection_state, 'created', e.created_at, 'last_seen', s.last_seen_at) x
    from empires e join empire_state s on s.empire_id = e.id where p_q is null or e.name ilike '%' || p_q || '%' order by s.power desc limit 50) q), '[]'); end $$;
grant execute on function public.v2_admin_analytics(), public.v2_admin_players(text) to authenticated;
drop table if exists public.v2_flags, public.v2_devices, public.v2_synthetic;
commit;
