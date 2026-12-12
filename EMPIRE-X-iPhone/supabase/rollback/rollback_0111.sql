-- تراجع 0111 (الحكم والسياسة): يحذف جداول/دوال الحكم وتأثيراتها فقط؛ لا يمس موارد/مباني/دول.
begin;
delete from public.v2_effect_instances where source like 'cab:%' or source like 'law:%' or source in ('pol','strike');
drop function if exists public.v2_media_up(text,text), public.v2_campaign(text,text), public.v2_pol_set(text,text), public.v2_law_propose(text,text),
  public.v2_cab_fire(text,text), public.v2_cab_hire(text,integer,text), public.v2_gov_idem(text,text), public.v2_gov_state(), public.v2_cab_cand(uuid,text,integer),
  public.v2_gov_settle(uuid), public.v2_camp_eff(uuid,text), public.v2_med_level(uuid), public.v2_pop(uuid), public.v2_corr(uuid), public.v2_cab_fx(uuid,text),
  public.v2_gov_fx(uuid,jsonb,text,integer), public.v2_ind_add(uuid,text,numeric), public.v2_gov_pay(uuid,numeric), public.v2_gov_ensure(uuid);
drop table if exists public.v2_gov_log, public.v2_media_levels, public.v2_camp_log, public.v2_camp_defs, public.v2_pol_defs, public.v2_laws, public.v2_law_defs,
  public.v2_gov, public.v2_cabinet, public.v2_ministry_defs;
delete from public.game_settings where key in ('v2.election_days','v2.law_cooldown_h','v2.pol_cooldown_h','v2.cab_cycle_h');
commit;
