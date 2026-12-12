-- تراجع 0112: يعيد v2_gov_state لتعريف 0111 ويحذف كائنات المالية فقط. لا يمس موارد/مباني/دول.
begin;
delete from public.v2_effect_instances where source in ('fin:rate','fin:cur','fin:infra');
create or replace function public.v2_gov_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); g v2_gov; s empire_state; out jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid);
  select * into g from v2_gov where empire_id = eid; select * into s from empire_state where empire_id = eid;
  out := jsonb_build_object(
    'server_time', now(),
    'ministries', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar,
        'minister', c.name, 'comp', round(c.comp), 'loy', round(c.loy), 'sal', c.sal,
        'effect', round((c.comp - 50) / 50 * d.eff_max, 4), 'eff_target', d.eff_target,
        'candidates', (select jsonb_agg(v2_cab_cand(eid, d.code, i)) from generate_series(0, 2) i)) order by d.ord)
      from v2_ministry_defs d join v2_cabinet c on c.empire_id = eid and c.ministry = d.code),
    'cab_cycle_end', to_timestamp((floor(extract(epoch from now()) / (3600 * v2_num('v2.cab_cycle_h', 6))) + 1) * 3600 * v2_num('v2.cab_cycle_h', 6)),
    'parliament', jsonb_build_object('support', round(g.par_sup), 'law_p', round(greatest(.1, least(.9, .25 + g.par_sup / 100 * .6 - (100 - s.stability) / 500)) * 100),
        'next_election', g.next_election, 'next_proposal', coalesce(g.par_last + make_interval(hours => v2_num('v2.law_cooldown_h', 6)::int), now())),
    'laws', (select jsonb_agg(jsonb_build_object('id', d.id, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'active', l.law_id is not null) order by d.ord)
      from v2_law_defs d left join v2_laws l on l.law_id = d.id and l.empire_id = eid),
    'pol', jsonb_build_object('current', g.pol, 'next_change', case when g.pol_at is null then now() else g.pol_at + make_interval(hours => v2_num('v2.pol_cooldown_h', 72)::int) end,
      'defs', (select jsonb_agg(to_jsonb(p) - 'effects' order by p.ord) from v2_pol_defs p)),
    'indicators', jsonb_build_object('popularity', round(v2_pop(eid)), 'corruption', round(v2_corr(eid)),
        'trust', round(greatest(0, least(100, 50 + g.trust_adj + s.stability * 0.2 - v2_corr(eid) * 0.3))),
        'unrest', round(greatest(0, least(100, 100 - (s.stability + s.satisfaction) / 2 + (v2_corr(eid) - 20) / 2))),
        'investor_conf', round(greatest(0, least(100, 50 + g.inv_adj + s.prosperity * 0.2))),
        'satisfaction', round(s.satisfaction), 'stability', round(s.stability), 'army_loyalty', round(s.army_loyalty), 'prosperity', round(s.prosperity), 'tax_rate', s.tax_rate,
        'strike_until', case when g.strike_until > now() then g.strike_until end),
    'campaigns', (select jsonb_agg(jsonb_build_object('id', c.id, 'icon', c.icon, 'name_ar', c.name_ar, 'name_en', c.name_en, 'gain_ar', c.gain_ar, 'cost', c.cost,
        'eff', v2_camp_eff(eid, c.id)) order by c.ord) from v2_camp_defs c),
    'media', (select jsonb_agg(jsonb_build_object('inst', m.inst, 'level', m.level, 'cost', round(1000 * power(1.5, m.level))) order by m.inst) from v2_media_levels m where m.empire_id = eid),
    'log', (select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'detail', x.detail, 'at', x.created_at)), '[]') from (select * from v2_gov_log where empire_id = eid order by id desc limit 15) x));
  return out;
end $$;
drop function if exists public.v2_swf_move(text,numeric,text), public.v2_bond_issue(numeric,text), public.v2_budget_set(jsonb,numeric,text), public.v2_bank_rate(numeric,text),
  public.v2_fin_idem(text,text), public.v2_fin_state(), public.v2_fin_settle(uuid), public.v2_debt_total(uuid), public.v2_inv_pen(uuid), public.v2_fin_spend_pct(jsonb), public.v2_fin_income(uuid), public.v2_fin_ensure(uuid);
drop table if exists public.v2_fin_hist, public.v2_bonds, public.v2_fin;
delete from public.game_settings where key in ('v2.bank_cooldown_min','v2.budget_cap','v2.expense_ratio','v2.bond_cap_per_hq','v2.bond_hours');
commit;
