-- تراجع 0120: يعيد v2_metric/الفترات إلى 0107 ويحذف كائنات 0120 (المهام الشهرية المُضافة فقط).
begin;
drop function if exists public.v2_admin_overview(), public.v2_admin_wev_spawn(uuid,text,text), public.v2_admin_content_set(text,text,jsonb,text), public.v2_prefs_set(jsonb), public.v2_prefs_get(), public.v2_alerts(), public.v2_season_state(), public.v2_season_close(uuid), public.v2_ach_claim(text,text), public.v2_ach_state(), public.v2_wev_respond(bigint,text), public.v2_wev_state(), public.v2_wev_lazy(uuid), public.v2_wev_spawn(uuid,text), public.v2_notify(uuid,text,text,text,text);
delete from public.v2_effect_instances where source like 'wev:%' or source like 'wevr:%';
delete from public.v2_periodic_claims where code in (select code from public.v2_periodic_defs where code in ('d_sport','d_wev','w_sport','w_spy','w_wev','m_build','m_train','m_war','m_trade','m_sport','m_wev'));
delete from public.v2_periodic_defs where code in ('d_sport','d_wev','w_sport','w_spy','w_wev','m_build','m_train','m_war','m_trade','m_sport','m_wev');
alter table public.v2_periodic_defs drop constraint if exists v2_periodic_defs_kind_check;
alter table public.v2_periodic_defs add constraint v2_periodic_defs_kind_check check (kind in ('daily','weekly'));
create or replace function public.v2_period_key(p_kind text) returns text language sql stable as $$ select case p_kind when 'daily' then to_char(now() at time zone 'UTC','YYYY-MM-DD') else to_char(now() at time zone 'UTC','IYYY-"W"IW') end $$;
create or replace function public.v2_period_start(p_kind text) returns timestamptz language sql stable as $$ select case p_kind when 'daily' then date_trunc('day', now() at time zone 'UTC') at time zone 'UTC' else date_trunc('week', now() at time zone 'UTC') at time zone 'UTC' end $$;
create or replace function public.v2_metric(p_empire uuid, p_metric text, p_since timestamptz) returns numeric language sql stable security definer set search_path = public as $$
  select case p_metric
    when 'buildings_total' then (select count(*) from build_queue where empire_id = p_empire and state = 'done' and completed_at >= p_since)
    when 'troops_trained' then (select coalesce(sum(n),0) from v2_train_queue where empire_id = p_empire and ends_at >= p_since and ends_at <= now())
    when 'trades' then (select count(*) from v2_trade_offers where (seller = p_empire or buyer = p_empire) and status = 'sold' and closed_at >= p_since)
    when 'battles' then (select count(*) from v2_battles where (attacker = p_empire or defender = p_empire) and at >= p_since)
    when 'battles_won' then (select count(*) from v2_battles where attacker = p_empire and win and at >= p_since)
    when 'aid' then (select count(*) from v2_aid_log where from_empire = p_empire and at >= p_since)
    when 'in_alliance' then (select count(*) from v2_alliance_members where empire_id = p_empire)
    else 0 end $$;
revoke all on function public.v2_metric(uuid, text, timestamptz) from public, anon, authenticated;
drop table if exists public.v2_prefs, public.v2_season_awards, public.v2_ach, public.v2_ach_defs, public.v2_wev_resp, public.v2_wev, public.v2_wev_defs;
delete from public.game_settings where key in ('v2.wev_gap_h','v2.season_award_1','v2.season_award_2','v2.season_award_3','v2.alert_tour_pct');
commit;
