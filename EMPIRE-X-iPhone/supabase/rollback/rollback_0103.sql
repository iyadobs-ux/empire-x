-- rollback 0103
begin;
update public.building_defs set g_cost = 1.19 where g_cost = 1.45;
delete from buildings where code in ('energy_plant','water_well','pharmacy','market','barracks') and level = 0;
delete from building_defs where code in ('energy_plant','water_well','pharmacy','market','barracks') and not exists (select 1 from buildings b where b.code=building_defs.code);
delete from game_settings where key in ('v2.terrain_bonus','v2.terrain_match_bonus','v2.style_econ_tax','v2.style_ind_prod','v2.style_mil_iron','v2.style_dev_pop','v2.style_dev_tax');
drop function if exists public.v2_res_mult(uuid,text) cascade;
create or replace function public.v2_accrue(p_empire uuid, p_hours numeric, p_at timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare s empire_state; eff numeric; r record; delta numeric; cap numeric; popcap numeric; food_need numeric; pm numeric; tm numeric;
begin
  if p_hours <= 0 then return; end if;
  select * into s from empire_state where empire_id = p_empire;
  eff := 0.6 + 0.4 * s.stability / 100;
  pm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.prod_mult' and expires_at > p_at), 0));
  tm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.tax_mult' and expires_at > p_at), 0));
  for r in select d.produces as res, sum(d.base_out * power(d.g_out, b.level - 1) * eff * p_hours * pm) as amt
           from buildings b join building_defs d on d.code = b.code
           where b.empire_id = p_empire and b.level > 0 and d.produces is not null group by d.produces loop
    delta := r.amt; cap := v2_cap(p_empire, r.res);
    update empire_resources set amount = case when cap is null then amount + delta else greatest(amount, least(cap, amount + delta)) end
      where empire_id = p_empire and res_code = r.res;
  end loop;
  -- ضرائب
  delta := s.pop * s.tax_rate * v2_num('v2.tax_gold_per_capita_h', 0.5) * (0.5 + 0.5 * s.stability / 100) * p_hours * tm;
  cap := v2_cap(p_empire, 'gold');
  update empire_resources set amount = greatest(amount, least(cap, amount + delta)) where empire_id = p_empire and res_code = 'gold';
  -- استهلاك الغذاء
  food_need := s.pop * v2_num('v2.pop_food_per_h', 0.01) * p_hours;
  update empire_resources set amount = greatest(0, amount - food_need) where empire_id = p_empire and res_code = 'food';
  -- السكان
  popcap := 8000 + 2000 * s.hq_level;
  update empire_state set pop = pop + (popcap - pop) * (1 - exp(-0.02 * p_hours)) where empire_id = p_empire;
end $$;
revoke all on function public.v2_accrue(uuid, numeric, timestamptz) from public, anon, authenticated;
commit;
