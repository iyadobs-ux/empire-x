-- EMPIRE X 2.0 — 0111: الحكم والسياسة (مجلس الوزراء، البرلمان والانتخابات، التوجه السياسي، الإعلام، مؤشرات الرئاسة)
-- خادمي بالكامل (RPC + RLS قراءة فقط). التراجع: supabase/rollback/rollback_0111.sql
begin;

create table if not exists public.v2_ministry_defs (
  code text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null,
  eff_target text not null, eff_max numeric not null, desc_ar text not null);
create table if not exists public.v2_cabinet (
  empire_id uuid not null references public.empires(id) on delete cascade, ministry text not null references public.v2_ministry_defs(code),
  name text not null, comp numeric not null, loy numeric not null, sal numeric not null default 0,
  hired_at timestamptz not null default now(), paid_at timestamptz not null default now(), primary key (empire_id, ministry));
create table if not exists public.v2_gov (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  pol text, pol_at timestamptz, par_sup numeric not null default 55 check (par_sup between 0 and 100),
  par_last timestamptz, next_election timestamptz not null, pop_adj numeric not null default 0, trust_adj numeric not null default 0,
  inv_adj numeric not null default 0, tour_adj numeric not null default 0, settled_at timestamptz not null default now(),
  strike_until timestamptz);
create table if not exists public.v2_law_defs (
  id text primary key, ord int not null, name_ar text not null, name_en text not null, desc_ar text not null, effects jsonb not null);
create table if not exists public.v2_laws (
  empire_id uuid not null references public.empires(id) on delete cascade, law_id text not null references public.v2_law_defs(id),
  enacted_at timestamptz not null default now(), primary key (empire_id, law_id));
create table if not exists public.v2_pol_defs (
  id text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null,
  gain_ar text not null, cost_ar text not null, effects jsonb not null);
create table if not exists public.v2_camp_defs (
  id text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null, gain_ar text not null,
  cost numeric not null, effects jsonb not null);
create table if not exists public.v2_camp_log (
  id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, camp text not null,
  eff numeric not null, created_at timestamptz not null default now());
create index if not exists v2_camp_log_idx on public.v2_camp_log (empire_id, camp, created_at desc);
create table if not exists public.v2_media_levels (
  empire_id uuid not null references public.empires(id) on delete cascade, inst text not null, level int not null default 0 check (level between 0 and 10),
  primary key (empire_id, inst));
create table if not exists public.v2_gov_log (
  id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, kind text not null,
  detail jsonb not null default '{}', created_at timestamptz not null default now());
create index if not exists v2_gov_log_idx on public.v2_gov_log (empire_id, created_at desc);

do $$ declare t text; begin
  foreach t in array array['v2_ministry_defs','v2_cabinet','v2_gov','v2_law_defs','v2_laws','v2_pol_defs','v2_camp_defs','v2_camp_log','v2_media_levels','v2_gov_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  foreach t in array array['v2_ministry_defs','v2_law_defs','v2_pol_defs','v2_camp_defs'] loop
    execute format('create policy %I on public.%I for select to authenticated using (true)', t || '_read', t);
  end loop;
  foreach t in array array['v2_cabinet','v2_gov','v2_laws','v2_camp_log','v2_media_levels','v2_gov_log'] loop
    execute format('create policy %I on public.%I for select to authenticated using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()))', t || '_own', t);
  end loop;
end $$;

-- تعريفات (قيم اختبارية قابلة للضبط)
insert into public.v2_ministry_defs values
('def',1,'🛡️','وزير الدفاع','Defense','ind.army_loyalty',0.30,'يرفع ولاء الجيش تدريجيًا بقدر الكفاءة'),
('fin',2,'💰','وزير المالية','Finance','mod.tax_mult',0.08,'يزيد الإيرادات الضريبية بقدر الكفاءة'),
('for',3,'🤝','وزير الخارجية','Foreign','ind.stability',0.10,'يدعم الاستقرار؛ يُربط بالدبلوماسية لاحقًا'),
('int',4,'👮','وزير الداخلية','Interior','ind.stability',0.30,'يرفع الاستقرار ويخفض الفساد'),
('hea',5,'🏥','وزير الصحة','Health','ind.satisfaction',0.30,'يرفع رضا الشعب تدريجيًا'),
('edu',6,'🎓','وزير التعليم','Education','ind.prosperity',0.30,'يرفع الازدهار تدريجيًا'),
('ind',7,'🏭','وزير الصناعة','Industry','mod.prod_mult',0.06,'يرفع إنتاج الموارد'),
('en',8,'🛢️','وزير الطاقة','Energy','mod.prod_mult',0.04,'يرفع إنتاج الموارد')
on conflict do nothing;
insert into public.v2_law_defs values
('inv',1,'قانون الاستثمار الأجنبي','Foreign investment','الإيرادات +3% • الازدهار +4','[{"t":"mod.tax_mult","v":0.03},{"t":"ind.prosperity","v":4},{"t":"adj.inv","v":4}]'),
('lab',2,'قانون العمل','Labor law','الرضا +2 • الإيرادات −2%','[{"t":"ind.satisfaction","v":2},{"t":"mod.tax_mult","v":-0.02}]'),
('env',3,'قانون حماية البيئة','Environment','الرضا +4 • الإنتاج −3%','[{"t":"ind.satisfaction","v":4},{"t":"mod.prod_mult","v":-0.03}]'),
('tax',4,'قانون الضريبة التصاعدية','Progressive tax','الرضا +4 • الإيرادات −3%','[{"t":"ind.satisfaction","v":4},{"t":"mod.tax_mult","v":-0.03}]'),
('def',5,'قانون الدفاع الوطني','National defense','الاستقرار +2 • ولاء الجيش +5 • الرضا −1','[{"t":"ind.stability","v":2},{"t":"ind.army_loyalty","v":5},{"t":"ind.satisfaction","v":-1}]'),
('anti',6,'قانون مكافحة الفساد','Anti-corruption','الفساد −8 • الثقة +3','[{"t":"adj.trust","v":3},{"t":"flag.corr","v":-8}]'),
('press',7,'قانون حرية الإعلام','Media freedom','الثقة +4 • الفساد −3 • الاستقرار −1','[{"t":"adj.trust","v":4},{"t":"ind.stability","v":-1},{"t":"flag.corr","v":-3}]'),
('cust',8,'قانون الجمارك','Customs','الإيرادات +2%','[{"t":"mod.tax_mult","v":0.02}]')
on conflict do nothing;
insert into public.v2_pol_defs values
('cons',1,'🏛️','المحافظ','Conservative','الاستقرار +10','الرضا −3','[{"t":"ind.stability","v":10},{"t":"ind.satisfaction","v":-3}]'),
('capi',2,'💰','الرأسمالي','Capitalist','الإيرادات +8%','الرضا −5','[{"t":"mod.tax_mult","v":0.08},{"t":"ind.satisfaction","v":-5}]'),
('soc',3,'👥','الاشتراكي','Socialist','الرضا +15','الإيرادات −4%','[{"t":"ind.satisfaction","v":15},{"t":"mod.tax_mult","v":-0.04}]'),
('peace',4,'🕊️','السلمي','Pacifist','مكاسب دبلوماسية +20% (تُفعَّل مع الدبلوماسية)','القوة العسكرية −10% (تُفعَّل مع الجيش)','[{"t":"meta.dip","v":20},{"t":"ind.army_loyalty","v":-4}]'),
('mil',5,'🛡️','العسكري','Military','ولاء الجيش +10','الرضا −6','[{"t":"ind.army_loyalty","v":10},{"t":"ind.satisfaction","v":-6}]'),
('ind',6,'🏭','الصناعي','Industrial','الإنتاج +8%','الازدهار −5','[{"t":"mod.prod_mult","v":0.08},{"t":"ind.prosperity","v":-5}]'),
('tech',7,'🔬','التكنولوجي','Technocrat','الأبحاث +20% (تُفعَّل مع الأبحاث)','الإيرادات −5%','[{"t":"meta.rp","v":20},{"t":"mod.tax_mult","v":-0.05}]'),
('env',8,'🌱','البيئي','Green','الرضا +15','الإنتاج −4%','[{"t":"ind.satisfaction","v":15},{"t":"mod.prod_mult","v":-0.04}]')
on conflict do nothing;
insert into public.v2_camp_defs values
('nat',1,'🏴','حملة وطنية','National campaign','ولاء الجيش +3',500,'{"loy":3}'),
('speech',2,'🎙️','خطاب رئاسي','Presidential speech','الشعبية +2',125,'{"pop":2}'),
('eco',3,'📊','حملة الإنجازات الاقتصادية','Economy campaign','الثقة بالحكومة +4',1250,'{"trust":4}'),
('fest',4,'🎆','احتفال وطني','National celebration','الرضا +5',2000,'{"sat":5}'),
('inv',5,'💼','حملة تشجيع الاستثمار','Investment campaign','ثقة المستثمرين +5',1500,'{"inv":5}'),
('hlth',6,'💉','حملة التوعية الصحية','Health campaign','الرضا +3',750,'{"sat":3}'),
('cult',7,'🎭','مهرجان ثقافي','Cultural festival','الرضا +4',1250,'{"sat":4}'),
('press',8,'📰','مؤتمر صحفي حكومي','Press conference','الثقة +2',250,'{"trust":2}'),
('tour',9,'🌍','حملة سياحية دولية','Tourism campaign','الجاذبية السياحية +5',2500,'{"tour":5}')
on conflict do nothing;
insert into public.game_settings (key, value) values ('v2.election_days','7'),('v2.law_cooldown_h','6'),('v2.pol_cooldown_h','72'),('v2.cab_cycle_h','6')
on conflict (key) do nothing;

-- ===== دوال مساعدة داخلية =====
create or replace function public.v2_gov_ensure(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into v2_gov (empire_id, next_election) values (p_empire, now() + make_interval(days => v2_num('v2.election_days', 7)::int))
    on conflict do nothing;
  insert into v2_cabinet (empire_id, ministry, name, comp, loy, sal)
    select p_empire, code, 'وزير بالإنابة', 40, 50, 0 from v2_ministry_defs on conflict do nothing;
  insert into v2_media_levels (empire_id, inst) select p_empire, x from unnest(array['tv','radio','press','agency','studio']) x on conflict do nothing;
end $$;

create or replace function public.v2_gov_pay(p_empire uuid, p_gold numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_gold <= 0 then return; end if;
  if (select amount from empire_resources where empire_id = p_empire and res_code = 'gold') < p_gold then raise exception 'INSUFFICIENT_GOLD'; end if;
  update empire_resources set amount = amount - p_gold where empire_id = p_empire and res_code = 'gold';
end $$;

create or replace function public.v2_ind_add(p_empire uuid, p_col text, p_delta numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_col not in ('satisfaction','stability','army_loyalty','prosperity') then raise exception 'EFFECT_TARGET_INVALID'; end if;
  execute format('update empire_state set %I = least(100, greatest(0, %I + $2)) where empire_id = $1', p_col, p_col) using p_empire, p_delta;
end $$;

-- تطبيق/عكس تأثيرات (mods دائمة عبر v2_effect_instances؛ المؤشرات دفعة واحدة)
create or replace function public.v2_gov_fx(p_empire uuid, p_effects jsonb, p_source text, p_sign int) returns void
language plpgsql security definer set search_path = public as $$
declare e jsonb; t text; v numeric;
begin
  delete from v2_effect_instances where empire_id = p_empire and source = p_source;
  for e in select * from jsonb_array_elements(p_effects) loop
    t := e ->> 't'; v := (e ->> 'v')::numeric;
    if t in ('mod.prod_mult','mod.tax_mult') then
      if p_sign > 0 then insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (p_empire, t, v, p_source, now() + interval '3650 days'); end if;
    elsif t like 'ind.%' then perform v2_ind_add(p_empire, substr(t, 5), v * p_sign);
    elsif t = 'adj.trust' then update v2_gov set trust_adj = trust_adj + v * p_sign where empire_id = p_empire;
    elsif t = 'adj.inv' then update v2_gov set inv_adj = inv_adj + v * p_sign where empire_id = p_empire;
    end if; -- flag.* و meta.* لا تُطبَّق هنا (تُحسب/تُفعَّل في أنظمتها)
  end loop;
end $$;

create or replace function public.v2_cab_fx(p_empire uuid, p_min text) returns void
language plpgsql security definer set search_path = public as $$
declare d v2_ministry_defs; c v2_cabinet;
begin
  select * into d from v2_ministry_defs where code = p_min; select * into c from v2_cabinet where empire_id = p_empire and ministry = p_min;
  delete from v2_effect_instances where empire_id = p_empire and source = 'cab:' || p_min;
  if d.eff_target like 'mod.%' then
    insert into v2_effect_instances (empire_id, target, value, source, expires_at)
      values (p_empire, d.eff_target, (c.comp - 50) / 50 * d.eff_max, 'cab:' || p_min, now() + interval '3650 days');
  end if;
end $$;

create or replace function public.v2_corr(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0, least(100, 40 - 6 * ((select comp from v2_cabinet where empire_id = p_empire and ministry = 'int') - 50) / 50
    + coalesce((select sum((e ->> 'v')::numeric) from v2_laws l join v2_law_defs d on d.id = l.law_id, jsonb_array_elements(d.effects) e
                where l.empire_id = p_empire and e ->> 't' = 'flag.corr'), 0)))
$$;

create or replace function public.v2_pop(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0, least(100, .55 * s.satisfaction + .25 * s.stability + 15 + g.pop_adj - (v2_corr(p_empire) - 20) * .3))
  from empire_state s join v2_gov g on g.empire_id = s.empire_id where s.empire_id = p_empire
$$;

create or replace function public.v2_med_level(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$ select coalesce(avg(level), 0) from v2_media_levels where empire_id = p_empire $$;

create or replace function public.v2_camp_eff(p_empire uuid, p_camp text) returns numeric
language sql stable security definer set search_path = public as $$
  select round((power(0.6, (select count(*) from v2_camp_log where empire_id = p_empire and camp = p_camp and created_at > now() - interval '24 hours'))
    * (0.5 + (s.satisfaction + s.stability) / 200) * (1 + v2_med_level(p_empire) * 0.04))::numeric, 3)
  from empire_state s where s.empire_id = p_empire
$$;

-- تسوية كسولة: رواتب، خبرة، تأثير الوزارات، دعم البرلمان، الانتخابات، الإضراب
create or replace function public.v2_gov_settle(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare g v2_gov; h numeric; c record; d record; cost numeric; gold numeric; won boolean; ph numeric; us numeric; sat numeric; stb numeric;
begin
  perform v2_gov_ensure(p_empire);
  select * into g from v2_gov where empire_id = p_empire for update;
  h := least(48, floor(extract(epoch from (now() - g.settled_at)) / 3600));
  if h >= 1 then
    for c in select * from v2_cabinet where empire_id = p_empire loop
      select * into d from v2_ministry_defs where code = c.ministry;
      if c.sal > 0 then
        cost := c.sal * h; select amount into gold from empire_resources where empire_id = p_empire and res_code = 'gold';
        if gold >= cost then
          update empire_resources set amount = amount - cost where empire_id = p_empire and res_code = 'gold';
          update v2_cabinet set comp = least(95, comp + 0.02 * h), loy = least(100, loy + 0.1 * h) where empire_id = p_empire and ministry = c.ministry;
        else
          update v2_cabinet set loy = greatest(0, loy - 3 * h) where empire_id = p_empire and ministry = c.ministry;
        end if;
        if (select loy from v2_cabinet where empire_id = p_empire and ministry = c.ministry) < 25 then
          update v2_cabinet set name = 'وزير بالإنابة', comp = 40, loy = 50, sal = 0 where empire_id = p_empire and ministry = c.ministry;
          perform v2_cab_fx(p_empire, c.ministry);
          insert into v2_gov_log (empire_id, kind, detail) values (p_empire, 'resign', jsonb_build_object('ministry', c.ministry, 'name', c.name));
        end if;
      end if;
      if d.eff_target like 'ind.%' then
        perform v2_ind_add(p_empire, substr(d.eff_target, 5), (c.comp - 50) / 50 * d.eff_max * h);
      elsif d.eff_target like 'mod.%' then perform v2_cab_fx(p_empire, c.ministry);
      end if;
    end loop;
    ph := v2_pop(p_empire);
    update v2_gov set par_sup = greatest(0, least(100, par_sup + (ph - par_sup) * (1 - power(0.97, h)))), settled_at = settled_at + make_interval(hours => h::int) where empire_id = p_empire;
  end if;
  select * into g from v2_gov where empire_id = p_empire;
  if now() >= g.next_election then
    won := random() < greatest(0.15, least(0.9, v2_pop(p_empire) / 100));
    if won then update v2_gov set par_sup = least(100, par_sup + 8) where empire_id = p_empire;
    else
      update v2_cabinet set name = 'وزير بالإنابة', comp = 40, loy = 50, sal = 0, hired_at = now() where empire_id = p_empire;
      update v2_gov set par_sup = 45, pop_adj = pop_adj - 3 where empire_id = p_empire;
      for d in select code from v2_ministry_defs loop perform v2_cab_fx(p_empire, d.code); end loop;
    end if;
    update v2_gov set next_election = now() + make_interval(days => v2_num('v2.election_days', 7)::int) where empire_id = p_empire;
    insert into v2_gov_log (empire_id, kind, detail) values (p_empire, 'election', jsonb_build_object('won', won));
  end if;
  -- إضرابات: اضطراب مرتفع ⇒ −5% إنتاج لـ6 ساعات (مرة واحدة أثناء قيامها)
  select satisfaction, stability into sat, stb from empire_state where empire_id = p_empire;
  us := 100 - (stb + sat) / 2 + (v2_corr(p_empire) - 20) / 2;
  if us >= 60 and not exists (select 1 from v2_effect_instances where empire_id = p_empire and source = 'strike' and expires_at > now()) then
    insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (p_empire, 'mod.prod_mult', -0.05, 'strike', now() + interval '6 hours');
    update v2_gov set strike_until = now() + interval '6 hours' where empire_id = p_empire;
    insert into v2_gov_log (empire_id, kind, detail) values (p_empire, 'strike', jsonb_build_object('unrest', round(us)));
  end if;
end $$;

-- مرشحو الوزارة: حتميون لكل (إمبراطورية، وزارة، خانة، دورة 6 ساعات)؛ الخادم يعيد الحساب عند التعيين
create or replace function public.v2_cab_cand(p_empire uuid, p_min text, p_slot int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cyc bigint := floor(extract(epoch from now()) / (3600 * v2_num('v2.cab_cycle_h', 6))); h bigint; comp int; loy int; fn text[] := array['أحمد','خالد','سالم','ناصر','فيصل','يوسف','هاني','طارق','ماجد','رامي','سامر','عادل'];
        ln text[] := array['الراشد','المنصور','الحكيم','العزيز','النجار','الصالح','الفارس','الخطيب','البدوي','الشامي'];
begin
  h := abs(hashtextextended(p_empire::text || p_min || p_slot::text || cyc::text, 7));
  comp := 35 + (h % 56)::int; loy := 40 + ((h / 97) % 51)::int;
  return jsonb_build_object('slot', p_slot, 'name', fn[1 + ((h / 13) % 12)::int] || ' ' || ln[1 + ((h / 211) % 10)::int], 'comp', comp, 'loy', loy,
    'sal', round(20 + comp * 1.2), 'cost', round(20 + comp * 1.2) * 24);
end $$;

-- ===== RPCs للاعب =====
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

create or replace function public.v2_gov_idem(p_fn text, p_idem text, out uid uuid, out eid uuid, out cached jsonb) returns record
language plpgsql security definer set search_path = public as $$
begin
  uid := auth.uid(); eid := v2_my_empire();
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  select response into cached from v2_idem where user_id = uid and fn = p_fn and key = p_idem;
  if cached is null then perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); end if;
end $$;

create or replace function public.v2_cab_hire(p_min text, p_slot int, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; cand jsonb; out jsonb; st empire_state;
begin
  select * into uid, eid, cached from v2_gov_idem('cab_hire', p_idem); if cached is not null then return cached; end if;
  if p_slot not between 0 and 2 then raise exception 'SLOT_INVALID'; end if;
  if not exists (select 1 from v2_ministry_defs where code = p_min) then raise exception 'MINISTRY_UNKNOWN'; end if;
  select * into st from empire_state where empire_id = eid; if st.protection_state = 'revoked' then raise exception 'NOT_ALLOWED'; end if;
  cand := v2_cab_cand(eid, p_min, p_slot);
  perform v2_gov_pay(eid, (cand ->> 'cost')::numeric);
  update v2_cabinet set name = cand ->> 'name', comp = (cand ->> 'comp')::numeric, loy = (cand ->> 'loy')::numeric, sal = (cand ->> 'sal')::numeric,
    hired_at = now(), paid_at = now() where empire_id = eid and ministry = p_min;
  perform v2_cab_fx(eid, p_min);
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'hire', jsonb_build_object('ministry', p_min) || cand);
  insert into audit_log (actor, action, detail) values (uid, 'v2.cab_hire', jsonb_build_object('empire', eid, 'ministry', p_min));
  out := jsonb_build_object('ok', true, 'minister', cand);
  insert into v2_idem values (uid, 'cab_hire', p_idem, out); return out;
end $$;

create or replace function public.v2_cab_fire(p_min text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('cab_fire', p_idem); if cached is not null then return cached; end if;
  if not exists (select 1 from v2_ministry_defs where code = p_min) then raise exception 'MINISTRY_UNKNOWN'; end if;
  update v2_cabinet set name = 'وزير بالإنابة', comp = 40, loy = 50, sal = 0, hired_at = now(), paid_at = now() where empire_id = eid and ministry = p_min;
  perform v2_cab_fx(eid, p_min);
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'fire', jsonb_build_object('ministry', p_min));
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'cab_fire', p_idem, out); return out;
end $$;

create or replace function public.v2_law_propose(p_law text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; g v2_gov; d v2_law_defs; s empire_state; p numeric; ok boolean; yes int; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('law_propose', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_law_defs where id = p_law; if not found then raise exception 'LAW_UNKNOWN'; end if;
  if exists (select 1 from v2_laws where empire_id = eid and law_id = p_law) then raise exception 'LAW_ACTIVE'; end if;
  select * into g from v2_gov where empire_id = eid;
  if g.par_last is not null and now() < g.par_last + make_interval(hours => v2_num('v2.law_cooldown_h', 6)::int) then raise exception 'COOLDOWN'; end if;
  select * into s from empire_state where empire_id = eid;
  p := greatest(.1, least(.9, .25 + g.par_sup / 100 * .6 - (100 - s.stability) / 500));
  ok := random() < p; yes := round(case when ok then 55 + random() * 25 else 25 + random() * 24 end);
  update v2_gov set par_last = now() where empire_id = eid;
  if ok then
    insert into v2_laws (empire_id, law_id) values (eid, p_law);
    perform v2_gov_fx(eid, d.effects, 'law:' || p_law, 1);
  else update v2_gov set pop_adj = pop_adj - 2 where empire_id = eid; end if;
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'law', jsonb_build_object('law', p_law, 'passed', ok, 'yes', yes));
  insert into audit_log (actor, action, detail) values (uid, 'v2.law', jsonb_build_object('empire', eid, 'law', p_law, 'passed', ok));
  out := jsonb_build_object('passed', ok, 'yes_pct', yes); insert into v2_idem values (uid, 'law_propose', p_idem, out); return out;
end $$;

create or replace function public.v2_pol_set(p_pol text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; g v2_gov; nw v2_pol_defs; od v2_pol_defs; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('pol_set', p_idem); if cached is not null then return cached; end if;
  select * into nw from v2_pol_defs where id = p_pol; if not found then raise exception 'POL_UNKNOWN'; end if;
  select * into g from v2_gov where empire_id = eid;
  if g.pol = p_pol then raise exception 'ALREADY_SET'; end if;
  if g.pol is not null and now() < g.pol_at + make_interval(hours => v2_num('v2.pol_cooldown_h', 72)::int) then raise exception 'COOLDOWN'; end if;
  if g.pol is not null then select * into od from v2_pol_defs where id = g.pol; perform v2_gov_fx(eid, od.effects, 'pol', -1); end if;
  perform v2_gov_fx(eid, nw.effects, 'pol', 1);
  update v2_gov set pol = p_pol, pol_at = now() where empire_id = eid;
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'pol', jsonb_build_object('pol', p_pol));
  insert into audit_log (actor, action, detail) values (uid, 'v2.pol', jsonb_build_object('empire', eid, 'pol', p_pol));
  out := jsonb_build_object('ok', true, 'pol', p_pol); insert into v2_idem values (uid, 'pol_set', p_idem, out); return out;
end $$;

create or replace function public.v2_campaign(p_camp text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_camp_defs; e numeric; f jsonb; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('campaign', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_camp_defs where id = p_camp; if not found then raise exception 'CAMPAIGN_UNKNOWN'; end if;
  perform v2_gov_pay(eid, d.cost);
  e := v2_camp_eff(eid, p_camp); f := d.effects;
  insert into v2_camp_log (empire_id, camp, eff) values (eid, p_camp, e);
  if f ? 'loy' then perform v2_ind_add(eid, 'army_loyalty', (f ->> 'loy')::numeric * e); end if;
  if f ? 'sat' then perform v2_ind_add(eid, 'satisfaction', (f ->> 'sat')::numeric * e); end if;
  if f ? 'pop' then update v2_gov set pop_adj = pop_adj + (f ->> 'pop')::numeric * e where empire_id = eid; end if;
  if f ? 'trust' then update v2_gov set trust_adj = trust_adj + (f ->> 'trust')::numeric * e where empire_id = eid; end if;
  if f ? 'inv' then update v2_gov set inv_adj = inv_adj + (f ->> 'inv')::numeric * e where empire_id = eid; end if;
  if f ? 'tour' then update v2_gov set tour_adj = tour_adj + (f ->> 'tour')::numeric * e where empire_id = eid; end if;
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'campaign', jsonb_build_object('camp', p_camp, 'eff', e));
  out := jsonb_build_object('ok', true, 'eff', e); insert into v2_idem values (uid, 'campaign', p_idem, out); return out;
end $$;

create or replace function public.v2_media_up(p_inst text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; lv int; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('media_up', p_idem); if cached is not null then return cached; end if;
  select level into lv from v2_media_levels where empire_id = eid and inst = p_inst; if lv is null then raise exception 'INST_UNKNOWN'; end if;
  if lv >= 10 then raise exception 'MAX_LEVEL'; end if;
  perform v2_gov_pay(eid, round(1000 * power(1.5, lv)));
  update v2_media_levels set level = level + 1 where empire_id = eid and inst = p_inst;
  out := jsonb_build_object('ok', true, 'level', lv + 1); insert into v2_idem values (uid, 'media_up', p_idem, out); return out;
end $$;

-- صلاحيات: داخلية بلا وصول للعميل؛ العامة للمصادَق فقط
do $$ declare f text; begin
  foreach f in array array['v2_gov_ensure(uuid)','v2_gov_pay(uuid,numeric)','v2_ind_add(uuid,text,numeric)','v2_gov_fx(uuid,jsonb,text,integer)','v2_cab_fx(uuid,text)','v2_corr(uuid)','v2_pop(uuid)',
    'v2_med_level(uuid)','v2_camp_eff(uuid,text)','v2_gov_settle(uuid)','v2_cab_cand(uuid,text,integer)','v2_gov_idem(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['v2_gov_state()','v2_cab_hire(text,integer,text)','v2_cab_fire(text,text)','v2_law_propose(text,text)','v2_pol_set(text,text)','v2_campaign(text,text)','v2_media_up(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
commit;
