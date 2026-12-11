-- 0103: تأثيرات فعلية لتوجه الحاكم والتضاريس + محتوى اقتصادي موسّع + نمو تكلفة 1.45 (قيم اختبارية غير معتمدة تجاريًا)
begin;
insert into public.game_settings (key, value) values
 ('v2.terrain_bonus','0.05'),('v2.terrain_match_bonus','0.05'),('v2.style_econ_tax','0.08'),('v2.style_ind_prod','0.06'),
 ('v2.style_mil_iron','0.08'),('v2.style_dev_pop','0.5'),('v2.style_dev_tax','0.03')
on conflict (key) do nothing;

-- مباني جديدة (طاقة/مياه/دواء/سوق/ثكنة) — تُنتج عبر نفس محرك التراكم
insert into public.building_defs (code, kind, name_ar, name_en, produces, base_out, base_cost, base_time_s, unlock_hq, sort) values
 ('energy_plant','producer','محطة الطاقة','Power Plant','energy',400,'{"gold":2500,"stone":1200,"iron":600}',120,3,8),
 ('water_well','producer','بئر المياه','Water Well','water',400,'{"gold":1500,"stone":900}',90,3,9),
 ('pharmacy','producer','مصنع الدواء','Pharmacy','medicine',120,'{"gold":3000,"wood":1000,"stone":800}',150,4,10),
 ('market','tax','السوق','Market','gold',700,'{"gold":2000,"wood":1200,"stone":800}',100,3,11),
 ('barracks','military','الثكنة','Barracks',null,0,'{"gold":2500,"wood":1500,"iron":1000}',150,4,12)
on conflict (code) do nothing;
insert into public.buildings (empire_id, code, level) select e.id, d.code, 0 from empires e cross join building_defs d
  where d.code in ('energy_plant','water_well','pharmacy','market','barracks') on conflict do nothing;
update public.building_defs set g_cost = 1.45 where g_cost = 1.19;

create or replace function public.v2_res_mult(p_empire uuid, p_res text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare e record; c record; m numeric := 1;
begin
  select ruler_style, cell_id into e from empires where id = p_empire;
  if not found then return 1; end if;
  select terrain, resource_type into c from land_cells where id = e.cell_id;
  if e.ruler_style = 'industrial' and p_res in ('wood','stone','iron') then m := m + v2_num('v2.style_ind_prod', 0.06); end if;
  if e.ruler_style = 'military' and p_res = 'iron' then m := m + v2_num('v2.style_mil_iron', 0.08); end if;
  if (c.terrain = 'plains' and p_res = 'food') or (c.terrain = 'forest' and p_res = 'wood') or (c.terrain = 'mountain' and p_res in ('stone','iron'))
     or (c.terrain = 'desert' and p_res in ('energy','gold')) then m := m + v2_num('v2.terrain_bonus', 0.05); end if;
  if c.resource_type = p_res then m := m + v2_num('v2.terrain_match_bonus', 0.05); end if;
  return m;
end $$;
revoke all on function public.v2_res_mult(uuid, text) from public, anon, authenticated;

create or replace function public.v2_accrue(p_empire uuid, p_hours numeric, p_at timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare s empire_state; eff numeric; r record; delta numeric; cap numeric; popcap numeric; food_need numeric; pm numeric; tm numeric; sty text;
begin
  if p_hours <= 0 then return; end if;
  select * into s from empire_state where empire_id = p_empire;
  select ruler_style into sty from empires where id = p_empire;
  eff := 0.6 + 0.4 * s.stability / 100;
  pm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.prod_mult' and expires_at > p_at), 0));
  tm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.tax_mult' and expires_at > p_at), 0));
  for r in select d.produces as res, sum(d.base_out * power(d.g_out, b.level - 1) * eff * p_hours * pm) as amt
           from buildings b join building_defs d on d.code = b.code
           where b.empire_id = p_empire and b.level > 0 and d.produces is not null group by d.produces loop
    delta := r.amt * v2_res_mult(p_empire, r.res); cap := v2_cap(p_empire, r.res);
    update empire_resources set amount = case when cap is null then amount + delta else greatest(amount, least(cap, amount + delta)) end
      where empire_id = p_empire and res_code = r.res;
  end loop;
  delta := s.pop * s.tax_rate * v2_num('v2.tax_gold_per_capita_h', 0.5) * (0.5 + 0.5 * s.stability / 100) * p_hours * tm
           * (1 + case sty when 'economic' then v2_num('v2.style_econ_tax', 0.08) when 'developmental' then v2_num('v2.style_dev_tax', 0.03) else 0 end);
  cap := v2_cap(p_empire, 'gold');
  update empire_resources set amount = greatest(amount, least(cap, amount + delta)) where empire_id = p_empire and res_code = 'gold';
  food_need := s.pop * v2_num('v2.pop_food_per_h', 0.01) * p_hours;
  update empire_resources set amount = greatest(0, amount - food_need) where empire_id = p_empire and res_code = 'food';
  popcap := 8000 + 2000 * s.hq_level;
  update empire_state set pop = pop + (popcap - pop) * (1 - exp(-0.02 * (1 + case when sty = 'developmental' then v2_num('v2.style_dev_pop', 0.5) else 0 end) * p_hours)) where empire_id = p_empire;
end $$;
revoke all on function public.v2_accrue(uuid, numeric, timestamptz) from public, anon, authenticated;
commit;
