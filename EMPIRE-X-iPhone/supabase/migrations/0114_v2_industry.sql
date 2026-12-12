-- EMPIRE X 2.0 — 0114: الصناعة (12 مصنعًا بسلاسل مواد/طاقة/عمالة)، البنية التحتية (10 قطاعات)، المشاريع الوطنية (8)
-- يربط: المالية (تصنيف/متأخرات/عملة) + الاستقرار + الإنتاج + الضرائب + القدرة العسكرية الصناعية. لا يحذف بيانات. التراجع: rollback_0114.sql
begin;

create table if not exists public.v2_fac_defs (
  code text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null,
  inputs jsonb not null default '{}', outputs jsonb not null, jobs int not null, hq_min int not null, cost jsonb not null);
create table if not exists public.v2_factories (
  empire_id uuid not null references public.empires(id) on delete cascade, code text not null references public.v2_fac_defs(code),
  level int not null default 0 check (level between 0 and 10), primary key (empire_id, code));
create table if not exists public.v2_infra_defs (
  sec text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null, cost jsonb not null, desc_ar text not null);
create table if not exists public.v2_infra (
  empire_id uuid not null references public.empires(id) on delete cascade, sec text not null references public.v2_infra_defs(sec),
  level int not null default 0 check (level between 0 and 10), primary key (empire_id, sec));
create table if not exists public.v2_proj_defs (
  id text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null, desc_ar text not null,
  cost jsonb not null, hours numeric not null, hq_min int not null, fx jsonb not null);
create table if not exists public.v2_projects (
  empire_id uuid not null references public.empires(id) on delete cascade, proj text not null references public.v2_proj_defs(id),
  started_at timestamptz not null default now(), ends_at timestamptz not null, state text not null default 'active' check (state in ('active','done')),
  primary key (empire_id, proj));
create table if not exists public.v2_industry (
  empire_id uuid primary key references public.empires(id) on delete cascade, settled_at timestamptz not null default now(),
  gdp_h numeric not null default 0, unemp numeric not null default 0.25, labor numeric not null default 1, upkeep_ok numeric not null default 1,
  mil_cap numeric not null default 0, export_total numeric not null default 0);

do $$ declare t text; begin
  foreach t in array array['v2_fac_defs','v2_factories','v2_infra_defs','v2_infra','v2_proj_defs','v2_projects','v2_industry'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  foreach t in array array['v2_fac_defs','v2_infra_defs','v2_proj_defs'] loop
    execute format('create policy %I on public.%I for select to authenticated using (true)', t || '_read', t);
  end loop;
  foreach t in array array['v2_factories','v2_infra','v2_projects','v2_industry'] loop
    execute format('create policy %I on public.%I for select to authenticated using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()))', t || '_own', t);
  end loop;
end $$;

insert into public.v2_fac_defs (code, ord, icon, name_ar, name_en, inputs, outputs, jobs, hq_min, cost) values
 ('power',1,'⚡','محطة الكهرباء','Power plant','{"wood":120}','{"energy":500}',60,2,'{"gold":4000,"wood":2000}'),
 ('water',2,'💧','محطة المياه','Water plant','{"energy":60}','{"water":400}',50,2,'{"gold":3500,"stone":1500}'),
 ('refinery',3,'🛢️','مصفاة الوقود','Refinery','{"iron":70,"energy":50}','{"fuel":300}',80,3,'{"gold":6000,"iron":1500}'),
 ('pharma',4,'💊','مصنع الأدوية','Pharma','{"water":50,"energy":40}','{"medicine":100}',70,3,'{"gold":7000,"stone":1000}'),
 ('textile',5,'🧵','مصنع النسيج','Textiles','{"energy":30,"water":20}','{"gold":500}',60,2,'{"gold":3000,"wood":1000}'),
 ('foodproc',6,'🥫','تصنيع الأغذية','Food processing','{"food":150,"energy":30}','{"gold":650}',55,2,'{"gold":3500,"wood":1000}'),
 ('steel',7,'🏭','مصنع الصلب','Steel','{"iron":90,"energy":60}','{"gold":900}',90,3,'{"gold":6500,"stone":2000}'),
 ('cars',8,'🚗','مصنع السيارات','Automotive','{"iron":80,"energy":70,"fuel":20}','{"gold":1200}',110,5,'{"gold":12000,"iron":3000}'),
 ('defense',9,'🛡️','الصناعات الدفاعية','Defense industry','{"iron":110,"energy":70,"fuel":20}','{"gold":800,"mil":10}',120,6,'{"gold":20000,"iron":5000}'),
 ('elec',10,'💻','مصنع الإلكترونيات','Electronics','{"energy":80,"iron":30}','{"gold":1500}',100,6,'{"gold":15000,"iron":2000}'),
 ('ships',11,'🚢','أحواض السفن','Shipyards','{"iron":120,"energy":60,"fuel":30}','{"gold":1700}',120,7,'{"gold":18000,"iron":5000}'),
 ('aero',12,'✈️','صناعات الطيران','Aerospace','{"iron":100,"energy":90,"fuel":50}','{"gold":2200}',130,8,'{"gold":25000,"iron":6000}')
on conflict (code) do nothing;
insert into public.v2_infra_defs (sec, ord, icon, name_ar, name_en, cost, desc_ar) values
 ('road',1,'🛣️','الطرق والجسور','Roads','{"gold":3000,"stone":1500}','+0.4% إنتاج و+1% تجارة لكل مستوى'),
 ('rail',2,'🚆','السكك الحديدية','Rail','{"gold":4000,"iron":1000}','+0.3% إنتاج و+1% تجارة لكل مستوى'),
 ('air',3,'🛫','المطارات','Airports','{"gold":5000,"iron":1000}','+0.2% ضرائب و+1% تجارة لكل مستوى'),
 ('port',4,'🚢','الموانئ','Ports','{"gold":5000,"wood":1500}','+0.3% ضرائب و+1% تجارة لكل مستوى'),
 ('power',5,'⚡','شبكة الطاقة','Power grid','{"gold":4500,"iron":800}','+3% كفاءة المصانع لكل مستوى'),
 ('water',6,'💧','شبكة المياه','Water grid','{"gold":3500,"stone":1500}','+3% كفاءة المصانع لكل مستوى'),
 ('tele',7,'📡','الاتصالات والتقنية','Telecom','{"gold":4000,"iron":600}','+0.2% إنتاج لكل مستوى'),
 ('health',8,'🏥','البنية الصحية','Health','{"gold":3500,"stone":1200}','+0.04 رضا/س لكل مستوى'),
 ('edu',9,'🎓','البنية التعليمية','Education','{"gold":3500,"stone":1200}','+0.04 ازدهار/س لكل مستوى'),
 ('urban',10,'🏙️','التطوير العمراني','Urban','{"gold":4000,"stone":2000}','+2% عمالة و+0.2% ضرائب لكل مستوى')
on conflict (sec) do nothing;
insert into public.v2_proj_defs (id, ord, icon, name_ar, name_en, desc_ar, cost, hours, hq_min, fx) values
 ('railnet',1,'🚄','شبكة القطار السريع','High-speed rail','ربط المدن: +3% إنتاج و+1% ضرائب','{"gold":60000,"stone":20000,"iron":10000}',24,6,'[{"t":"mod.prod_mult","v":0.03},{"t":"mod.tax_mult","v":0.01}]'),
 ('megadam',2,'🌊','السد العملاق','Mega dam','طاقة رخيصة: +2% إنتاج و+4 استقرار','{"gold":80000,"stone":30000}',36,8,'[{"t":"mod.prod_mult","v":0.02},{"t":"ind.stability","v":4}]'),
 ('smartcity',3,'🏙️','المدينة الذكية','Smart city','+3% ضرائب و+5 ازدهار','{"gold":70000,"iron":8000}',24,7,'[{"t":"mod.tax_mult","v":0.03},{"t":"ind.prosperity","v":5}]'),
 ('natuniv',4,'🎓','الجامعة الوطنية','National university','+8 ازدهار و+3 ثقة مستثمرين','{"gold":50000,"stone":15000}',24,5,'[{"t":"ind.prosperity","v":8},{"t":"adj.inv","v":3}]'),
 ('grandport',5,'⚓','الميناء الكبير','Grand port','+2% ضرائب و+1% إنتاج','{"gold":65000,"stone":20000,"iron":12000}',30,7,'[{"t":"mod.tax_mult","v":0.02},{"t":"mod.prod_mult","v":0.01}]'),
 ('shield',6,'🛡️','درع الدفاع الوطني','Defense shield','+8 ولاء الجيش و+3 استقرار و+50 قدرة صناعية عسكرية','{"gold":90000,"iron":30000}',48,9,'[{"t":"ind.army_loyalty","v":8},{"t":"ind.stability","v":3},{"t":"meta.mil_cap","v":50}]'),
 ('ecozone',7,'🏗️','المنطقة الاقتصادية الحرة','Free economic zone','+4% ضرائب و+2% إنتاج','{"gold":100000,"stone":20000}',48,8,'[{"t":"mod.tax_mult","v":0.04},{"t":"mod.prod_mult","v":0.02}]'),
 ('space',8,'🚀','برنامج الفضاء','Space program','+10 ازدهار و+5 ثقة مستثمرين و+2% إنتاج','{"gold":150000,"iron":40000}',72,10,'[{"t":"ind.prosperity","v":10},{"t":"adj.inv","v":5},{"t":"mod.prod_mult","v":0.02}]')
on conflict (id) do nothing;
insert into public.game_settings (key, value) values ('v2.fac_upkeep_h','10'),('v2.infra_upkeep_h','15'),('v2.fac_cost_growth','1.6'),('v2.infra_cost_growth','1.5'),('v2.workers_share','0.30')
on conflict (key) do nothing;

create or replace function public.v2_pay_res(p_empire uuid, p_cost jsonb, p_mult numeric default 1) returns void
language plpgsql security definer set search_path = public as $$
declare r record; have numeric;
begin
  for r in select key, value::numeric * p_mult as v from jsonb_each_text(p_cost) loop
    select amount into have from empire_resources where empire_id = p_empire and res_code = r.key for update;
    if have is null or have < ceil(r.v) then raise exception 'INSUFFICIENT_%', upper(r.key); end if;
  end loop;
  for r in select key, value::numeric * p_mult as v from jsonb_each_text(p_cost) loop
    update empire_resources set amount = amount - ceil(r.v) where empire_id = p_empire and res_code = r.key;
  end loop;
end $$;

create or replace function public.v2_infra_lvl(p_empire uuid, p_sec text) returns int
language sql stable security definer set search_path = public as $$ select coalesce((select level from v2_infra where empire_id = p_empire and sec = p_sec), 0) $$;

create or replace function public.v2_trade_mult(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select (1 + 0.01 * (v2_infra_lvl(p_empire, 'road') + v2_infra_lvl(p_empire, 'rail') + v2_infra_lvl(p_empire, 'air') + v2_infra_lvl(p_empire, 'port')))
       * (1 + greatest(-0.15, least(0.15, (100 - coalesce((select cur from v2_fin where empire_id = p_empire), 100)) * 0.005))) $$;

create or replace function public.v2_infra_fx(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare ok numeric := coalesce((select upkeep_ok from v2_industry where empire_id = p_empire), 1); pm numeric; tm numeric;
begin
  pm := ok * (0.004 * v2_infra_lvl(p_empire, 'road') + 0.003 * v2_infra_lvl(p_empire, 'rail') + 0.002 * v2_infra_lvl(p_empire, 'tele'));
  tm := ok * (0.002 * v2_infra_lvl(p_empire, 'air') + 0.003 * v2_infra_lvl(p_empire, 'port') + 0.002 * v2_infra_lvl(p_empire, 'urban'));
  delete from v2_effect_instances where empire_id = p_empire and source like 'infra:%';
  if pm > 0 then insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (p_empire, 'mod.prod_mult', pm, 'infra:prod', now() + interval '3650 days'); end if;
  if tm > 0 then insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (p_empire, 'mod.tax_mult', tm, 'infra:tax', now() + interval '3650 days'); end if;
end $$;

-- التسوية الصناعية الكسولة (حتى 12 ساعة غياب): عمالة، طاقة، مواد، إنتاج، تصدير، صيانة، بطالة، إنجاز المشاريع
create or replace function public.v2_ind_settle(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare ind v2_industry; s empire_state; h int; i int; f record; o record; ip record; pr record; workers numeric; jobs numeric; lf numeric; ef numeric; pm numeric; xm numeric; ok numeric;
        run numeric; ratio numeric; need numeric; have numeric; amt numeric; gdp numeric := 0; mil numeric := 0; exp_t numeric := 0; upk numeric; gold numeric; cap numeric;
        unemp numeric; fr numeric; dsat numeric := 0; dpro numeric := 0; price numeric; urban int; lastgdp numeric := 0; lastunemp numeric := 0.25;
begin
  insert into v2_industry (empire_id) values (p_empire) on conflict do nothing;
  select * into ind from v2_industry where empire_id = p_empire for update;
  -- إنجاز المشاريع الوطنية (مستقل عن الساعات)
  perform v2_gov_ensure(p_empire);
  for pr in select p.proj, d.fx from v2_projects p join v2_proj_defs d on d.id = p.proj where p.empire_id = p_empire and p.state = 'active' and p.ends_at <= now() loop
    update v2_projects set state = 'done' where empire_id = p_empire and proj = pr.proj;
    perform v2_gov_fx(p_empire, pr.fx, 'proj:' || pr.proj, 1);
    update v2_industry set mil_cap = mil_cap + coalesce((select sum((e ->> 'v')::numeric) from jsonb_array_elements(pr.fx) e where e ->> 't' = 'meta.mil_cap'), 0) where empire_id = p_empire;
    insert into v2_gov_log (empire_id, kind, detail) values (p_empire, 'project', jsonb_build_object('proj', pr.proj));
  end loop;
  h := least(12, floor(extract(epoch from (now() - ind.settled_at)) / 3600))::int;
  if h < 1 then return; end if;
  urban := v2_infra_lvl(p_empire, 'urban');
  ef := least(1.3, 1 + 0.03 * (v2_infra_lvl(p_empire, 'power') + v2_infra_lvl(p_empire, 'water')));
  xm := v2_trade_mult(p_empire);
  for i in 1..h loop
    select * into s from empire_state where empire_id = p_empire;
    workers := s.pop * (v2_num('v2.workers_share', 0.30) + 0.02 * urban);
    select coalesce(sum(fa.level * d.jobs), 0) into jobs from v2_factories fa join v2_fac_defs d on d.code = fa.code where fa.empire_id = p_empire and fa.level > 0;
    lf := case when jobs <= 0 then 1 else least(1, workers / jobs) end;
    -- الصيانة (مصانع + بنية تحتية): عجز الذهب يخفّض الكفاءة والتأثيرات 50%
    select coalesce(sum(level), 0) * v2_num('v2.fac_upkeep_h', 10) + (select coalesce(sum(level), 0) from v2_infra where empire_id = p_empire) * v2_num('v2.infra_upkeep_h', 15)
      into upk from v2_factories where empire_id = p_empire;
    select amount into gold from empire_resources where empire_id = p_empire and res_code = 'gold';
    if upk <= 0 then ok := 1; elsif gold >= upk then ok := 1; update empire_resources set amount = amount - upk where empire_id = p_empire and res_code = 'gold';
    else ok := 0.5; update empire_resources set amount = 0 where empire_id = p_empire and res_code = 'gold'; end if;
    pm := 1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.prod_mult' and expires_at > now()), 0));
    gdp := 0;
    for f in select fa.code, fa.level, d.inputs, d.outputs from v2_factories fa join v2_fac_defs d on d.code = fa.code where fa.empire_id = p_empire and fa.level > 0 order by d.ord loop
      run := lf * ok; ratio := 1;
      for ip in select key, value::numeric as q from jsonb_each_text(f.inputs) loop
        need := ip.q * f.level * run;
        if need > 0 then select amount into have from empire_resources where empire_id = p_empire and res_code = ip.key; ratio := least(ratio, coalesce(have, 0) / need); end if;
      end loop;
      run := run * ratio;
      if run > 0 then
        for ip in select key, value::numeric as q from jsonb_each_text(f.inputs) loop
          update empire_resources set amount = greatest(0, amount - ip.q * f.level * run) where empire_id = p_empire and res_code = ip.key;
        end loop;
        for o in select key, value::numeric as q from jsonb_each_text(f.outputs) loop
          amt := o.q * f.level * ef * pm * run;
          if o.key = 'mil' then mil := mil + amt;
          else
            if o.key = 'gold' then amt := amt * xm; exp_t := exp_t + amt; end if;
            cap := v2_cap(p_empire, o.key);
            update empire_resources set amount = case when cap is null then amount + amt else greatest(amount, least(cap, amount + amt)) end where empire_id = p_empire and res_code = o.key;
            price := case o.key when 'gold' then 1 when 'energy' then 1.5 when 'water' then 1.5 when 'fuel' then 4 when 'medicine' then 6 else 1 end;
            gdp := gdp + amt * price;
          end if;
        end loop;
      end if;
    end loop;
    -- بطالة: خط أساس 25% تخفضه الوظائف المشغولة؛ أقل من 10% يرفع الرضا وأعلى يخفضه
    fr := least(1, jobs * lf / greatest(1, s.pop));
    unemp := greatest(0.03, 0.25 - fr * 0.6);
    dsat := dsat - (unemp - 0.10) * 0.2 + 0.04 * v2_infra_lvl(p_empire, 'health') * ok;
    dpro := dpro + least(0.5, gdp / 20000) + 0.04 * v2_infra_lvl(p_empire, 'edu') * ok;
    lastgdp := gdp; lastunemp := unemp;
    update v2_industry set labor = lf, upkeep_ok = ok where empire_id = p_empire;
  end loop;
  perform v2_ind_add(p_empire, 'satisfaction', greatest(-3, least(3, dsat)));
  perform v2_ind_add(p_empire, 'prosperity', greatest(-3, least(3, dpro)));
  update v2_industry set settled_at = ind.settled_at + make_interval(hours => h), gdp_h = lastgdp, unemp = lastunemp,
    mil_cap = mil_cap + mil, export_total = export_total + exp_t where empire_id = p_empire;
  perform v2_infra_fx(p_empire);
end $$;

-- ربط التسوية الصناعية بكل تسوية عامة (اللقطة، المالية، الحكم…): الإنتاج مستمر بعد الخروج والعودة
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'v2_settle_core' and pronamespace = 'public'::regnamespace) then
    alter function public.v2_settle_at(uuid, timestamptz) rename to v2_settle_core;
  end if;
end $$;
create or replace function public.v2_settle_at(p_empire uuid, p_now timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform v2_settle_core(p_empire, p_now);
  perform v2_ind_settle(p_empire);
end $$;
revoke all on function public.v2_settle_at(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.v2_settle_core(uuid, timestamptz) from public, anon, authenticated;

create or replace function public.v2_ind_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); s empire_state; ind v2_industry; sc numeric; fin v2_fin; workers numeric; jobs numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); perform v2_fin_settle(eid);
  select * into s from empire_state where empire_id = eid; select * into ind from v2_industry where empire_id = eid; select * into fin from v2_fin where empire_id = eid;
  sc := v2_rating_score(eid);
  workers := s.pop * (v2_num('v2.workers_share', 0.30) + 0.02 * v2_infra_lvl(eid, 'urban'));
  select coalesce(sum(fa.level * d.jobs), 0) into jobs from v2_factories fa join v2_fac_defs d on d.code = fa.code where fa.empire_id = eid and fa.level > 0;
  return jsonb_build_object('server_time', now(), 'hq', s.hq_level, 'gdp_h', round(ind.gdp_h), 'unemp', round(ind.unemp * 100, 1), 'labor', round(ind.labor * 100), 'upkeep_ok', ind.upkeep_ok,
    'workers', round(workers), 'jobs', jobs, 'mil_cap', round(ind.mil_cap), 'export_total', round(ind.export_total), 'trade_mult', round(v2_trade_mult(eid), 3),
    'rating', v2_rating_letter(sc), 'financing_ok', (sc >= 45 and coalesce(fin.arrears, 0) = 0), 'cost_mult', round(1 + v2_rating_spread(eid) * 0.05, 3),
    'upkeep_h', (select coalesce(sum(level), 0) from v2_factories where empire_id = eid) * v2_num('v2.fac_upkeep_h', 10) + (select coalesce(sum(level), 0) from v2_infra where empire_id = eid) * v2_num('v2.infra_upkeep_h', 15),
    'factories', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'inputs', d.inputs, 'outputs', d.outputs, 'jobs', d.jobs,
        'hq_min', d.hq_min, 'level', coalesce(fa.level, 0), 'next_cost', (select jsonb_object_agg(k, ceil(v::numeric * power(v2_num('v2.fac_cost_growth', 1.6), coalesce(fa.level, 0)))) from jsonb_each_text(d.cost) x(k, v))) order by d.ord)
      from v2_fac_defs d left join v2_factories fa on fa.code = d.code and fa.empire_id = eid),
    'infra', (select jsonb_agg(jsonb_build_object('sec', d.sec, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'level', coalesce(i.level, 0),
        'next_cost', (select jsonb_object_agg(k, ceil(v::numeric * power(v2_num('v2.infra_cost_growth', 1.5), coalesce(i.level, 0)))) from jsonb_each_text(d.cost) x(k, v))) order by d.ord)
      from v2_infra_defs d left join v2_infra i on i.sec = d.sec and i.empire_id = eid),
    'projects', (select jsonb_agg(jsonb_build_object('id', d.id, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'hours', d.hours, 'hq_min', d.hq_min,
        'cost', (select jsonb_object_agg(k, ceil(v::numeric * (1 + v2_rating_spread(eid) * 0.05))) from jsonb_each_text(d.cost) x(k, v)),
        'state', p.state, 'ends_at', p.ends_at) order by d.ord)
      from v2_proj_defs d left join v2_projects p on p.proj = d.id and p.empire_id = eid),
    'res', (select jsonb_object_agg(res_code, floor(amount)) from empire_resources where empire_id = eid));
end $$;

create or replace function public.v2_fac_up(p_code text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_fac_defs; lvl int; s empire_state; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('fac_up', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_fac_defs where code = p_code; if not found then raise exception 'FACTORY_UNKNOWN'; end if;
  select * into s from empire_state where empire_id = eid;
  if s.hq_level < d.hq_min then raise exception 'HQ_TOO_LOW'; end if;
  select coalesce(level, 0) into lvl from v2_factories where empire_id = eid and code = p_code;
  lvl := coalesce(lvl, 0);
  if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
  if lvl >= s.hq_level + 2 then raise exception 'HQ_TOO_LOW'; end if;
  perform v2_pay_res(eid, d.cost, power(v2_num('v2.fac_cost_growth', 1.6), lvl));
  insert into v2_factories (empire_id, code, level) values (eid, p_code, 1) on conflict (empire_id, code) do update set level = v2_factories.level + 1;
  insert into audit_log (actor, action, detail) values (uid, 'v2.fac_up', jsonb_build_object('empire', eid, 'code', p_code, 'to', lvl + 1));
  out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'fac_up', p_idem, out); return out;
end $$;

create or replace function public.v2_infra_up(p_sec text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_infra_defs; lvl int; s empire_state; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('infra_up', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_infra_defs where sec = p_sec; if not found then raise exception 'INFRA_UNKNOWN'; end if;
  select * into s from empire_state where empire_id = eid;
  lvl := v2_infra_lvl(eid, p_sec);
  if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
  if lvl >= s.hq_level then raise exception 'HQ_TOO_LOW'; end if;
  perform v2_pay_res(eid, d.cost, power(v2_num('v2.infra_cost_growth', 1.5), lvl));
  insert into v2_infra (empire_id, sec, level) values (eid, p_sec, 1) on conflict (empire_id, sec) do update set level = v2_infra.level + 1;
  perform v2_infra_fx(eid);
  insert into audit_log (actor, action, detail) values (uid, 'v2.infra_up', jsonb_build_object('empire', eid, 'sec', p_sec, 'to', lvl + 1));
  out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'infra_up', p_idem, out); return out;
end $$;

create or replace function public.v2_proj_start(p_proj text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; d v2_proj_defs; s empire_state; fin v2_fin; sc numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('proj_start', p_idem); if cached is not null then return cached; end if;
  select * into d from v2_proj_defs where id = p_proj; if not found then raise exception 'PROJECT_UNKNOWN'; end if;
  select * into s from empire_state where empire_id = eid; select * into fin from v2_fin where empire_id = eid;
  if s.hq_level < d.hq_min then raise exception 'HQ_TOO_LOW'; end if;
  if exists (select 1 from v2_projects where empire_id = eid and proj = p_proj) then raise exception 'PROJECT_EXISTS'; end if;
  if exists (select 1 from v2_projects where empire_id = eid and state = 'active') then raise exception 'PROJECT_BUSY'; end if;
  sc := v2_rating_score(eid);
  if sc < 45 or coalesce(fin.arrears, 0) > 0 then raise exception 'FINANCING_DENIED'; end if;
  perform v2_pay_res(eid, d.cost, 1 + v2_rating_spread(eid) * 0.05);
  insert into v2_projects (empire_id, proj, ends_at) values (eid, p_proj, now() + make_interval(secs => d.hours * 3600));
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'project_start', jsonb_build_object('proj', p_proj));
  insert into audit_log (actor, action, detail) values (uid, 'v2.proj_start', jsonb_build_object('empire', eid, 'proj', p_proj));
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'proj_start', p_idem, out); return out;
end $$;

do $$ declare f text; begin
  foreach f in array array['v2_pay_res(uuid,jsonb,numeric)','v2_infra_lvl(uuid,text)','v2_trade_mult(uuid)','v2_infra_fx(uuid)','v2_ind_settle(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['v2_ind_state()','v2_fac_up(text,text)','v2_infra_up(text,text)','v2_proj_start(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
commit;
