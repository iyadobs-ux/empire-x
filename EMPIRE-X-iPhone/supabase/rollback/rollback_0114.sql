-- تراجع 0114: يعيد v2_settle_at لتعريف النواة (0105) ويحذف كائنات الصناعة. لا يمس موارد/مباني/دول.
begin;
delete from public.v2_effect_instances where source like 'infra:%' or source like 'proj:%';
drop function if exists public.v2_settle_at(uuid, timestamptz);
alter function public.v2_settle_core(uuid, timestamptz) rename to v2_settle_at;
drop function if exists public.v2_proj_start(text,text), public.v2_infra_up(text,text), public.v2_fac_up(text,text), public.v2_ind_state(), public.v2_ind_settle(uuid),
  public.v2_infra_fx(uuid), public.v2_trade_mult(uuid), public.v2_infra_lvl(uuid,text), public.v2_pay_res(uuid,jsonb,numeric);
drop table if exists public.v2_industry, public.v2_projects, public.v2_proj_defs, public.v2_infra, public.v2_infra_defs, public.v2_factories, public.v2_fac_defs;
delete from public.game_settings where key in ('v2.fac_upkeep_h','v2.infra_upkeep_h','v2.fac_cost_growth','v2.infra_cost_growth','v2.workers_share');
commit;
