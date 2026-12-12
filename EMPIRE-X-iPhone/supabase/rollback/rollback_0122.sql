-- تراجع 0122: يعيد v2_rel_add/v2_rp_rate/v2_decision_run لنسخها السابقة (0118/0115/0101) ويحذف كائنات 0122 فقط.
begin;
drop function if exists public.v2_econ_state(), public.v2_biz_claim(text), public.v2_biz_up(text,text), public.v2_biz_state(), public.v2_biz_collect(uuid), public.v2_biz_rate(uuid), public.v2_decisions_state(), public.v2_deleg_set(text,boolean,text), public.v2_deleg_run(uuid), public.v2_decide(text,text,text), public.v2_dec_avail(uuid,text), public.v2_dec_mult(uuid,text);
create or replace function public.v2_rel_add(p_x uuid, p_y uuid, p_d numeric) returns void language plpgsql security definer set search_path = public as $$
begin
 insert into v2_rel (a, b, score) values (least(p_x, p_y), greatest(p_x, p_y), least(100, greatest(-100, p_d))) on conflict (a, b) do update set score = least(100, greatest(-100, v2_rel.score + p_d));
end $$;
create or replace function public.v2_rp_rate(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select 5 + 3 * coalesce((select (bud ->> 'rsch')::numeric from v2_fin where empire_id = p_empire), 5)
    + 4 * v2_infra_lvl(p_empire, 'edu') + 3 * v2_infra_lvl(p_empire, 'tele')
    + case when exists (select 1 from v2_projects where empire_id = p_empire and proj = 'natuniv' and state = 'done') then 10 else 0 end $$;
-- v2_decision_run: أعد تطبيق تعريفه من 0101؛ v2_admin_content_set/v2_admin_overview: من 0120.
delete from public.v2_decision_log where decision_id in ('trade_fair','subsidy_farms','health_campaign','police_reform','edu_reform','energy_grid','diplomatic_mission','army_parade','emergency_relief','martial_order');
delete from public.v2_decision_defs where id in ('trade_fair','subsidy_farms','health_campaign','police_reform','edu_reform','energy_grid','diplomatic_mission','army_parade','emergency_relief','martial_order');
drop table if exists public.v2_biz, public.v2_biz_defs, public.v2_deleg, public.v2_deleg_defs, public.v2_pol_sector;
alter table public.v2_decision_defs drop column if exists ministry, drop column if exists avail_ind, drop column if exists avail_lt, drop column if exists emergency;
delete from public.v2_setting_bounds where key in ('v2.biz_cap_h','v2.deleg_fee_pct','v2.deleg_mult');
delete from public.game_settings where key in ('v2.biz_cap_h','v2.deleg_fee_pct','v2.deleg_mult');
commit;
