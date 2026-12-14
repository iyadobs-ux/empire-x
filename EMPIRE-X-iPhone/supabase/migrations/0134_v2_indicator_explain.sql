-- 0134: شرح المؤشرات (السكان/الاستقرار/الرضا/الازدهار + التعليم/الصحة): قراءة فقط من نفس معادلات 0100/0112/0114/0115 — لا تغيّر الاقتصاد.
begin;
create or replace function public.v2_explain() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; f v2_fin; bd jsonb; food numeric; tax numeric; sat jsonb := '[]'; stb jsonb := '[]'; pro jsonb := '[]'; popj jsonb := '[]';
  d_edu numeric; d_hea numeric; e_lvl int; h_lvl int; defeats int; fx record; unemp numeric;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select * into s from empire_state where empire_id = eid; select * into f from v2_fin where empire_id = eid;
  bd := coalesce(f.bud, '{"health":20,"edu":15,"def":25,"infra":10,"sec":10,"rsch":5,"soc":5}');
  select amount into food from empire_resources where empire_id = eid and res_code = 'food'; tax := s.tax_rate * 100;
  e_lvl := coalesce(v2_infra_lvl(eid, 'edu'), 0); h_lvl := coalesce(v2_infra_lvl(eid, 'health'), 0);
  d_hea := (coalesce((bd->>'health')::numeric, 20) - 20) * .4; d_edu := (coalesce((bd->>'edu')::numeric, 15) - 15) * .2;
  defeats := v2_defeat_count(eid);
  -- الرضا
  sat := sat || jsonb_build_array(jsonb_build_object('k','food','ar', case when food > 0 then 'الغذاء متوفر' else 'نقص الغذاء' end, 'v', case when food > 0 then 12 else -15 end, 'unit','target'));
  sat := sat || jsonb_build_array(jsonb_build_object('k','tax','ar','الضريبة '||round(tax)||'%','v', -least(30, 120 * greatest(0, s.tax_rate - 0.15)),'unit','target'));
  sat := sat || jsonb_build_array(jsonb_build_object('k','health','ar','ميزانية الصحة '||coalesce(bd->>'health','20')||'%','v', round(d_hea * 0.08, 3),'unit','per_h'));
  sat := sat || jsonb_build_array(jsonb_build_object('k','edu','ar','ميزانية التعليم '||coalesce(bd->>'edu','15')||'%','v', round(d_edu * 0.08, 3),'unit','per_h'));
  sat := sat || jsonb_build_array(jsonb_build_object('k','soc','ar','الرعاية الاجتماعية '||coalesce(bd->>'soc','5')||'%','v', round((coalesce((bd->>'soc')::numeric,5) - 5) * .5 * 0.08, 3),'unit','per_h'));
  if f.infl > 5 then sat := sat || jsonb_build_array(jsonb_build_object('k','infl','ar','التضخم '||round(f.infl,1)||'%','v', round(-(f.infl - 5) * 0.3, 3),'unit','per_h')); end if;
  if f.arrears > 0 then sat := sat || jsonb_build_array(jsonb_build_object('k','arrears','ar','متأخرات مالية','v',-0.3,'unit','per_h')); end if;
  -- الاستقرار
  stb := stb || jsonb_build_array(jsonb_build_object('k','mix','ar','0.6 × الرضا + 0.4 × ولاء الجيش','v', round(0.6 * s.satisfaction + 0.4 * s.army_loyalty, 1),'unit','target'));
  stb := stb || jsonb_build_array(jsonb_build_object('k','sec','ar','ميزانية الأمن '||coalesce(bd->>'sec','10')||'%','v', round((coalesce((bd->>'sec')::numeric,10) - 10) * .5 * 0.08, 3),'unit','per_h'));
  if tax > 30 then stb := stb || jsonb_build_array(jsonb_build_object('k','hightax','ar','ضريبة مرتفعة جدًا','v', round(-(tax - 30) * 2 * 0.08, 3),'unit','per_h')); end if;
  if defeats > 0 then stb := stb || jsonb_build_array(jsonb_build_object('k','war','ar','هزائم حديثة: '||defeats||' (خلال 48 س)','v', null,'unit','info')); end if;
  -- الازدهار
  pro := pro || jsonb_build_array(jsonb_build_object('k','edu','ar','ميزانية التعليم','v', round((coalesce((bd->>'edu')::numeric,15) - 15) * .5 * 0.05, 3),'unit','per_h'));
  pro := pro || jsonb_build_array(jsonb_build_object('k','infra','ar','ميزانية البنية التحتية','v', round((coalesce((bd->>'infra')::numeric,10) - 10) * .6 * 0.05, 3),'unit','per_h'));
  pro := pro || jsonb_build_array(jsonb_build_object('k','eduinfra','ar','البنية التعليمية مستوى '||e_lvl,'v', round(0.04 * e_lvl, 3),'unit','per_h'));
  -- السكان
  unemp := greatest(0, 1 - least(1, (select coalesce(sum(level), 0) from buildings where empire_id = eid and code not in ('hq','wall','tower','warehouse')) * 60.0 / greatest(1, s.pop)));
  popj := popj || jsonb_build_array(jsonb_build_object('k','pop','ar','السكان','v', s.pop,'unit','info'));
  popj := popj || jsonb_build_array(jsonb_build_object('k','cap','ar','سقف السكان (قصر '||s.hq_level||')','v', 8000 + 2000 * s.hq_level,'unit','info'));
  popj := popj || jsonb_build_array(jsonb_build_object('k','food','ar', case when food > 0 then 'غذاء كافٍ يدعم النمو' else 'نقص الغذاء يوقف النمو' end,'v', null,'unit','info'));
  popj := popj || jsonb_build_array(jsonb_build_object('k','unemp','ar','بطالة تقديرية '||round(unemp * 100)||'%','v', round(unemp, 3),'unit','info'));
  -- التأثيرات الفعّالة (مشاريع/قوانين/اشتراكات)
  return jsonb_build_object('satisfaction', jsonb_build_object('value', s.satisfaction, 'factors', sat),
    'stability', jsonb_build_object('value', s.stability, 'factors', stb),
    'prosperity', jsonb_build_object('value', s.prosperity, 'factors', pro),
    'population', jsonb_build_object('value', s.pop, 'factors', popj),
    'education', jsonb_build_object('budget_pct', coalesce((bd->>'edu')::numeric, 15), 'infra_level', e_lvl, 'upkeep_note', 'تُصرف من الميزانية العامة', 'research_bonus_pct', 4 * e_lvl, 'prosperity_per_h', round(0.04 * e_lvl + (coalesce((bd->>'edu')::numeric,15) - 15) * .5 * 0.05, 3)),
    'health', jsonb_build_object('budget_pct', coalesce((bd->>'health')::numeric, 20), 'infra_level', h_lvl, 'satisfaction_per_h', round(d_hea * 0.08, 3)),
    'effects', coalesce((select jsonb_agg(jsonb_build_object('target', target, 'value', value, 'source', source, 'ends', expires_at)) from v2_effect_instances where empire_id = eid and expires_at > now() and target in ('ind.stability','ind.prosperity','mod.prod_mult','mod.tax_mult')), '[]'));
end $$;
revoke all on function public.v2_explain() from public, anon; grant execute on function public.v2_explain() to authenticated;
commit;
