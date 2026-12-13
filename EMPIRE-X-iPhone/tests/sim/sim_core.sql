-- محاكاة اقتصادية شاملة تعمل على قواعد اللعبة الفعلية (دوال PL/pgSQL الحقيقية) مع "إزاحة الزمن":
-- كل خطوة تُرجِع كل الطوابع الزمنية في المخطط public إلى الخلف بمقدار الشريحة، فيبقى now() ثابتًا والفروق الزمنية صحيحة.
-- بيانات اصطناعية على PostgreSQL محلي فقط.
create table if not exists sim_bots(uid uuid primary key, eid uuid, persona text, strat text, sar numeric, p_session numeric, seed int);
alter table sim_bots add column if not exists join_day int not null default 0;
create table if not exists sim_metrics(day int, uid uuid, persona text, strat text, hq int, gold numeric, food numeric, wood numeric, stone numeric, iron numeric, gems numeric,
  power numeric, pop numeric, prosperity numeric, satisfaction numeric, stability numeric, blds int, rsch int, fac int, infra int, troops bigint, debt numeric, infl numeric, inc_h numeric, spent_sar numeric);
create table if not exists sim_err(code text primary key, n bigint not null default 0);
create table if not exists sim_ok(act text primary key, n bigint not null default 0);
create table if not exists sim_cols(tbl text, col text);
create table if not exists sim_srv(day int primary key, battles bigint, trades bigint, avg_price numeric, avg_infl numeric, avg_rate numeric, active int);
create sequence if not exists sim_seq;

create or replace function sim_k() returns text language sql as $$ select 'sm' || lpad(nextval('sim_seq')::text, 12, '0') $$;

-- تنفيذ محاولة؛ يسجل نجاحها/سبب فشلها
drop function if exists sim_try(text,text);
create or replace function sim_try(a_ text, q text) returns boolean language plpgsql as $$
begin execute q; insert into sim_ok(act, n) values (a_, 1) on conflict (act) do update set n = sim_ok.n + 1; return true;
exception when others then
  insert into sim_err(code, n) values (a_ || ':' || left(sqlerrm, 40), 1) on conflict (code) do update set n = sim_err.n + 1; return false; end $$;

create or replace function sim_shift(iv interval) returns void language plpgsql as $$
declare r record; begin
  if not exists (select 1 from sim_cols) then
    insert into sim_cols select c.table_name, c.column_name from information_schema.columns c join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
      where c.table_schema = 'public' and t.table_type = 'BASE TABLE' and c.data_type = 'timestamp with time zone' and c.is_generated = 'NEVER' and c.table_name not like 'sim\_%' and c.table_name not in ('v2_idem');
  end if;
  for r in select tbl, col from sim_cols loop
    execute format('update public.%I set %I = %I - $1 where %I is not null', r.tbl, r.col, r.col, r.col) using iv;
  end loop;
  delete from v2_idem where created_at < now() - interval '3 days';
exception when others then raise notice 'shift err %', sqlerrm; end $$;

create or replace function sim_pick(arr text[], seed int) returns text language sql immutable as $$ select arr[1 + (abs(seed) % array_length(arr, 1))] $$;


-- هل تكفي الموارد لتكلفة (jsonb) مضروبة في معامل؟
create or replace function sim_can(e uuid, cost jsonb, m numeric) returns boolean language sql stable as $$
  select not exists (select 1 from jsonb_each_text(cost) c left join empire_resources r on r.empire_id = e and r.res_code = c.key where coalesce(r.amount, 0) < ceil(c.value::numeric * m)) $$;

-- جلسة لاعب واحدة
create or replace function sim_session(b sim_bots, day int, slot int) returns void language plpgsql as $$
declare e uuid := b.eid; s text := b.strat; q record; c text; nn int; hq int; g numeric; ok boolean; tgt uuid; tj jsonb; sd int := b.seed + day * 7 + slot; att int; tax numeric;
  bld_pri text[]; rs_pri text[]; fc_pri text[]; if_pri text[]; tr_pri text[]; pol text; gm numeric; qid uuid; nb int;
begin
  perform set_config('request.jwt.claim.sub', b.uid::text, true);
  -- مطالبات يومية/أسبوعية ومهام
  if slot = 0 then
    perform sim_try('checkin', 'select v2_checkin()');
    for q in select code from v2_periodic_defs where enabled loop perform sim_try('periodic', format('select v2_periodic_claim(%L)', q.code)); end loop;
    for q in select code from v2_ach_defs loop perform sim_try('ach', format('select v2_ach_claim(%L, %L)', q.code, sim_k())); end loop;
    perform sim_try('quest', format('select v2_quest_claim(%L, %L)', 'ftue_q1', sim_k()));
    perform sim_try('quest', format('select v2_quest_claim(%L, %L)', 'ftue_q2', sim_k()));
    perform sim_try('tour', format('select v2_tour_claim(%L)', sim_k()));
  end if;
  perform sim_try('biz_claim', format('select v2_biz_claim(%L)', sim_k()));
  select (select hq_level from empire_state where empire_id = e) into hq;
  -- الأولويات حسب الاستراتيجية
  bld_pri := case s
    when 'econ' then array['treasury','market','farm','lumberyard','quarry','warehouse','mine']
    when 'mil' then array['barracks','mine','farm','quarry','lumberyard','warehouse','treasury','market']
    when 'ind' then array['quarry','mine','lumberyard','energy_plant','water_well','farm','warehouse','pharmacy','treasury','market']
    when 'dip' then array['treasury','market','farm','lumberyard','quarry','warehouse','mine']
    when 'tour' then array['market','treasury','farm','lumberyard','quarry','warehouse','mine','pharmacy']
    else array['farm','treasury','lumberyard','quarry','market','mine','warehouse','barracks','energy_plant','water_well','pharmacy'] end;
  -- إنفاق الجواهر/التسريع على طابور البناء الحالي
  perform v2_settle_at(e, now()); select hq_level into hq from empire_state where empire_id = e;
  -- القصر أولًا إن كان قابلًا للتحمل ولم يتجاوز الأساسيات بكثير، ثم الأدنى مستوى ضمن الأولويات (قابل للتحمل فقط)
  ok := false;
  if sim_can(e, v2_build_cost('hq', hq + 1), 1) then ok := sim_try('hq', format('select v2_build_start(%L, %L)', 'hq', sim_k())); end if;
  if not ok then
    att := 0;
    for q in select d.code from building_defs d left join buildings bb on bb.empire_id = e and bb.code = d.code
      where d.enabled and d.code = any(bld_pri) and d.unlock_hq <= hq and coalesce(bb.level, 0) + 1 <= hq and coalesce(bb.level, 0) < d.max_level
        and sim_can(e, v2_build_cost(d.code, coalesce(bb.level, 0) + 1), 1)
      order by coalesce(bb.level, 0), array_position(bld_pri, d.code) limit 2 loop
      exit when ok; ok := sim_try('build', format('select v2_build_start(%L, %L)', q.code, sim_k()));
    end loop;
  end if;
  select amount into g from empire_resources where empire_id = e and res_code = 'gold';
  -- بحث/مصانع/بنية تحتية/تحصينات
  rs_pri := case s when 'econ' then array['economy','industry','education','tech','agri','health','security','military'] when 'mil' then array['military','security','industry','agri','health','economy','education','tech']
    when 'ind' then array['industry','tech','agri','economy','education','health','security','military'] when 'dip' then array['education','health','economy','security','tech','agri','industry','military']
    when 'tour' then array['education','health','economy','tech','security','agri','industry','military'] else array['agri','economy','health','education','industry','security','tech','military'] end;
  perform v2_rsch_settle(e);
  if g >= 1000 then
    for q in select t.track from v2_rsch_defs t left join v2_rsch r on r.empire_id = e and r.track = t.track
      where coalesce(r.level, 0) < 10 and coalesce((select rp from v2_rsch_pool where empire_id = e), 0) >= ceil(v2_num('v2.rsch_base_rp', 100) * power(v2_num('v2.rsch_rp_growth', 1.6), coalesce(r.level, 0)))
        and g >= ceil(v2_num('v2.rsch_base_gold', 2000) * power(v2_num('v2.rsch_gold_growth', 1.5), coalesce(r.level, 0))) and t.track = any(rs_pri)
      order by array_position(rs_pri, t.track) limit 1 loop perform sim_try('rsch', format('select v2_rsch_up(%L, %L)', q.track, sim_k())); end loop;
  end if;
  fc_pri := case s when 'ind' then array['power','water','steel','refinery','cars','elec','pharma','textile','foodproc','defense','ships','aero'] when 'mil' then array['power','refinery','defense','steel','water','ships','aero']
    when 'econ' then array['power','textile','foodproc','steel','cars','elec'] else array['power','water','textile','foodproc'] end;
  if g >= 3000 then
    for q in select d.code from v2_fac_defs d left join v2_factories f on f.empire_id = e and f.code = d.code
      where d.hq_min <= hq and coalesce(f.level, 0) < least(10, hq + 2) and d.code = any(fc_pri) and sim_can(e, d.cost, power(v2_num('v2.fac_cost_growth', 1.6), coalesce(f.level, 0)))
      order by array_position(fc_pri, d.code) limit 1 loop perform sim_try('fac', format('select v2_fac_up(%L, %L)', q.code, sim_k())); end loop;
  end if;
  if_pri := case s when 'econ' then array['road','port','air','urban','tele','edu','health'] when 'tour' then array['air','port','road','health','edu','urban'] when 'ind' then array['power','water','road','rail','tele','urban']
    when 'mil' then array['road','power','health','edu'] else array['health','edu','road','urban','port'] end;
  if g >= 3000 then
    for q in select d.sec from v2_infra_defs d left join v2_infra f on f.empire_id = e and f.sec = d.sec
      where coalesce(f.level, 0) < least(10, hq) and d.sec = any(if_pri) and sim_can(e, d.cost, power(v2_num('v2.infra_cost_growth', 1.5), coalesce(f.level, 0)))
      order by array_position(if_pri, d.sec) limit 1 loop perform sim_try('infra', format('select v2_infra_up(%L, %L)', q.sec, sim_k())); end loop;
  end if;
  if g >= 3000 and s in ('mil','bal') then att := 0; foreach c in array array['wall','tower','aadef'] loop att := att + 1; exit when att > 3; exit when sim_try('fort', format('select v2_fort_up(%L, %L)', c, sim_k())); end loop; end if;
  -- الأعمال والمشاريع الكبرى
  if g >= 4000 and s in ('econ','tour','bal') then att := 0; foreach c in array array['retail','agri','shipping','bank','tech'] loop att := att + 1; exit when att > 3; exit when sim_try('biz_up', format('select v2_biz_up(%L, %L)', c, sim_k())); end loop; end if;
  if g >= 50000 and s in ('econ','ind','tour') and slot = 1 then att := 0; foreach c in array array['natuniv','smartcity','ecozone','railnet','grandport','megadam','space','shield'] loop att := att + 1; exit when att > 3; exit when sim_try('proj', format('select v2_proj_start(%L, %L)', c, sim_k())); end loop; end if;
  -- مصارف إضافية: شراء خشب/حجر من السوق عند النقص، واستثمار فائض الذهب في البورصة للجميع
  if slot <> 1 and (coalesce((select amount from empire_resources where empire_id = e and res_code = 'wood'), 0) < 4000 or coalesce((select amount from empire_resources where empire_id = e and res_code = 'stone'), 0) < 4000) then
    for q in select id from v2_trade_offers where status = 'open' and seller <> e and res in ('wood','stone') and server_id = (select server_id from empires where id = e) order by price_gold::numeric / n limit 1 loop perform sim_try('trade_buy', format('select v2_trade_buy(%s)', q.id)); end loop;
  end if;
  if g > 400000 and slot = 2 then perform sim_try('stk_buy', format('select v2_stk_buy(%L, %s, %L)', sim_pick(array['cars','food_p','pharma','elec','petro'], sd), 50, sim_k())); end if;
  -- الجيش
  if s in ('mil','bal') and coalesce((select level from buildings where empire_id = e and code = 'barracks'), 0) >= 1 then
    att := 0; foreach c in array array['cavalry','archer','infantry'] loop
      for nn in reverse 40..1 by 13 loop att := att + 1; exit when att > 3; exit when sim_try('train', format('select v2_train(%L, %s, %L)', c, nn, sim_k())); end loop;
    end loop;
  end if;
  -- الحروب: عسكري يهاجم الأضعف غير المحمي كل ~يومين، والمتوازن نادرًا
  if (s = 'mil' and (day + b.seed) % 2 = 0 and slot = 2) or (s = 'bal' and (day + b.seed) % 9 = 0 and slot = 2) then
    select (x->>'id')::uuid into tgt from jsonb_array_elements(v2_targets()) x where not (x->>'protected')::boolean and (x->>'power')::numeric <= greatest((select power from empire_state where empire_id = e) * 1.1, 1)
      order by md5((x->>'id') || sd::text) limit 1;
    if tgt is not null then
      select coalesce(jsonb_object_agg(code, n), '{}') into tj from v2_troops where empire_id = e and n > 0 and code in ('infantry','archer','cavalry');
      if tj <> '{}' then perform sim_try('attack', format('select v2_attack(%L, %L::jsonb, %L)', tgt, tj::text, sim_k())); end if;
    end if;
  end if;
  -- مالية: ميزانية/ضرائب أسبوعيًا، الأسهم، الفائدة
  if slot = 0 and day % 7 = 0 then
    tax := case s when 'econ' then 25 when 'mil' then 18 when 'ind' then 15 when 'dip' then 15 when 'tour' then 20 else 17 end;
    perform sim_try('budget', format('select v2_budget_set(%L::jsonb, %s, %L)', case s when 'mil' then '{"health":10,"edu":10,"def":35,"infra":10,"sec":15,"rsch":10,"soc":10}' when 'ind' then '{"health":15,"edu":15,"def":10,"infra":25,"sec":10,"rsch":20,"soc":5}'
       when 'econ' then '{"health":15,"edu":20,"def":10,"infra":25,"sec":10,"rsch":10,"soc":10}' else '{"health":20,"edu":15,"def":15,"infra":10,"sec":10,"rsch":15,"soc":5}' end, tax, sim_k()));
  end if;
  if s in ('econ','tour') and slot = 1 then
    select amount into gm from empire_resources where empire_id = e and res_code = 'gold';
    if gm > 60000 then perform sim_try('stk_buy', format('select v2_stk_buy(%L, %s, %L)', sim_pick(array['cars','food_p','pharma','elec','petro'], sd), 20, sim_k())); end if;
  end if;
  -- تجارة: بيع فائض الخشب/الحجر وشراء من السوق
  if s in ('econ','ind','dip') and slot = 1 then
    select amount into gm from empire_resources where empire_id = e and res_code = 'wood';
    if gm > 20000 then perform sim_try('trade_post', format('select v2_trade_post(%L, %s, %s)', 'wood', 5000, 6000)); end if;
    for q in select id from v2_trade_offers where status = 'open' and seller <> e and server_id = (select server_id from empires where id = e) order by price_gold::numeric / n limit 1 loop perform sim_try('trade_buy', format('select v2_trade_buy(%s)', q.id)); end loop;
  end if;
  -- دبلوماسية: تحالف/مساعدة/معاهدات
  if s = 'dip' then
    if slot = 0 then perform sim_try('ally_join', format('select v2_ally_join(%L)', (select id from v2_alliances order by created_at limit 1))); perform sim_try('ally_create', format('select v2_ally_create(%L, %L)', 'تحالف ' || b.seed, 'T' || b.seed)); end if;
    if slot = 1 then
      select eid into tgt from sim_bots where uid <> b.uid order by md5(uid::text || sd::text) limit 1;
      perform sim_try('treaty', format('select v2_treaty_propose(%L)', tgt));
      perform sim_try('aid', format('select v2_aid_send(%L, %L, %s)', tgt, 'wood', 500));
    end if;
  end if;
  -- قرارات سياسية وحملات
  if slot = 2 and day % 3 = 0 then
    perform sim_try('decision', format('select v2_apply_decision(%L, %L, %L)', sim_pick(array['trade_fair','subsidy_farms','health_campaign','edu_reform','energy_grid','diplomatic_mission'], sd), 'std', sim_k()));
    if s = 'mil' then perform sim_try('decision', format('select v2_apply_decision(%L, %L, %L)', 'army_parade', 'std', sim_k())); end if;
  end if;
  if slot = 2 and day % 5 = 0 then perform sim_try('campaign', format('select v2_campaign(%L, %L)', case s when 'tour' then 'tour' when 'econ' then 'inv' when 'mil' then 'nat' else 'fest' end, sim_k())); end if;
  if slot = 0 and day = 1 then
    perform sim_try('pol', format('select v2_pol_set(%L, %L)', case s when 'econ' then 'capi' when 'mil' then 'mil' when 'ind' then 'ind' when 'dip' then 'peace' when 'tour' then 'capi' else 'cons' end, sim_k()));
  end if;
  if slot = 1 and day % 10 = 0 and s in ('econ','ind','tour') then perform sim_try('law', format('select v2_law_propose(%L, %L)', case s when 'econ' then 'inv' when 'tour' then 'cust' else 'env' end, sim_k())); end if;
  if s in ('tour','dip') and slot = 1 then
    perform sim_try('sport_up', format('select v2_sport_up(%L, %L)', sim_pick(array['stadium','academy','coach'], sd), sim_k()));
    select eid into tgt from sim_bots where uid <> b.uid order by md5(uid::text || sd::text) limit 1; perform sim_try('sport_play', format('select v2_sport_play(%L, %L)', tgt, sim_k()));
  end if;
  -- الإنفاق الحقيقي (سيناريو): شراء حزم عبر دورة الشراء الفعلية ثم استهلاك التسريع
  if b.sar > 0 and slot = 0 and day % 30 = 1 then perform sim_pay(b); end if;
  if b.sar > 0 then
    for q in select id from v2_build_queue_for(e) limit 1 loop perform sim_try('gems_speed', format('select v2_gems_speedup(%s)', greatest(1, least(100, coalesce((select amount from empire_resources where empire_id = e and res_code = 'gems'), 0))::int))); end loop;
  end if;
end $$;

-- طابور البناء الحالي (للتسريع)
create or replace function v2_build_queue_for(p uuid) returns table(id uuid) language sql stable as $$ select q.id from build_queue q where q.empire_id = p and q.state = 'active' and q.ends_at > now() limit 1 $$;

-- الدفع الشهري (سيناريو): الميزانية بالريال تُصرف على المنتجات الفعلية (وضع sandbox بلا دفع حقيقي): VIP ثم ملكي إن اتسعت الميزانية ثم تسريع وجواهر
create or replace function sim_pay(b sim_bots) returns void language plpgsql as $$
declare rem numeric := b.sar; p record; r jsonb; ok boolean; cnt int;
begin
  perform set_config('request.jwt.claim.sub', b.uid::text, true);
  for p in select code, price_sar, grants from v2_shop_defs where enabled order by case code when 'vip_30' then 1 when 'royal_30' then 2 when 'gems_l' then 3 when 'gems_m' then 4 when 'speed_s' then 5 else 6 end loop
    cnt := 0;
    while rem >= p.price_sar and cnt < 30 loop
      cnt := cnt + 1;
      begin
        r := v2_purchase_start(p.code, sim_k());
        perform v2_purchase_confirm((r->>'id')::bigint, r->>'receipt');
        rem := rem - p.price_sar; insert into sim_ok(act, n) values ('pay_' || p.code, 1) on conflict (act) do update set n = sim_ok.n + 1;
        update sim_metrics_spend set spent = spent + p.price_sar where uid = b.uid;
      exception when others then
        insert into sim_err(code, n) values ('pay:' || left(sqlerrm, 40), 1) on conflict (code) do update set n = sim_err.n + 1; exit; end;
      exit when p.code in ('vip_30','royal_30');  -- اشتراك واحد في الشهر
    end loop;
  end loop;
end $$;
create table if not exists sim_metrics_spend(uid uuid primary key, spent numeric not null default 0);

-- إنشاء لاعب اصطناعي واحد (كل لاعب في معاملة مستقلة لأن اقتراح الخلايا STABLE)
drop function if exists sim_setup1(int,int,int);
create or replace function sim_setup1(i int, j int, n int, late int default 0) returns void language plpgsql as $$
declare sv uuid := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'; pers text[] := array['free_active','free_medium','free_inter','pay50','pay150','pay300','pay1000'];
  pp numeric[] := array[1, 0.34, 0.07, 1, 1, 1, 1]; sar numeric[] := array[0,0,0,50,150,300,1000];
  strs text[] := array['econ','mil','ind','dip','tour','bal']; u uuid := gen_random_uuid(); r jsonb; cell bigint;
begin
  insert into auth.users(id,email) values (u, 'sim' || n || '@t.test'); insert into profiles(id,display_name) values (u,'S' || n) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', u::text, true);
  cell := ((v2_suggest_cells(sv, 1))->0->>'cell_id')::bigint;
  r := v2_found_empire(sv, 'دولة ' || chr(1575 + n % 20) || chr(1575 + (n * 3) % 20) || chr(1575 + (n * 7) % 20) || n, 'عاصمة', 'حاكم', case strs[j] when 'mil' then 'military' when 'econ' then 'economic' when 'ind' then 'industrial' else 'developmental' end, '{}', '{}', '{}', cell, sim_k());
  perform v2_ftue_skip(sim_k());
  insert into sim_bots(uid,eid,persona,strat,sar,p_session,seed,join_day) values (u, (r->>'empire_id')::uuid, case when late > 0 then 'late_' else '' end || pers[i], strs[j], sar[i], pp[i], n, late);
  insert into sim_metrics_spend values (u, 0);
end $$;

create or replace function sim_snapshot(day int) returns void language plpgsql as $$
declare b sim_bots;
begin
  for b in select * from sim_bots loop
    insert into sim_metrics select day, b.uid, b.persona, b.strat, s.hq_level,
      (select amount from empire_resources where empire_id = b.eid and res_code = 'gold'), (select amount from empire_resources where empire_id = b.eid and res_code = 'food'),
      (select amount from empire_resources where empire_id = b.eid and res_code = 'wood'), (select amount from empire_resources where empire_id = b.eid and res_code = 'stone'),
      (select amount from empire_resources where empire_id = b.eid and res_code = 'iron'), (select amount from empire_resources where empire_id = b.eid and res_code = 'gems'),
      s.power, s.pop, s.prosperity, s.satisfaction, s.stability,
      (select coalesce(sum(level),0) from buildings where empire_id = b.eid), (select coalesce(sum(level),0) from v2_rsch where empire_id = b.eid),
      (select coalesce(sum(level),0) from v2_factories where empire_id = b.eid), (select coalesce(sum(level),0) from v2_infra where empire_id = b.eid),
      (select coalesce(sum(n),0) from v2_troops where empire_id = b.eid), (select coalesce(sum(amt),0) from v2_bonds where empire_id = b.eid),
      (select infl from v2_fin where empire_id = b.eid), null, (select spent from sim_metrics_spend where uid = b.uid)
    from empire_state s where s.empire_id = b.eid;
  end loop;
  insert into sim_srv select day, (select count(*) from v2_battles), (select count(*) from v2_trade_offers where status = 'sold'),
    (select avg(price_gold::numeric / n) from v2_trade_offers where status = 'sold'), (select avg(infl) from v2_fin), (select avg(rate) from v2_fin), (select count(*) from empire_state where last_seen_at > now() - interval '24 hours')
  on conflict on constraint sim_srv_pkey do nothing;
end $$;

-- شريحة زمنية: p_len ساعة، 3 شرائح/يوم (8 ساعات)
create or replace function sim_slice(day int, slot int) returns void language plpgsql as $$
declare b sim_bots;
begin
  perform sim_shift(interval '8 hours');
  for b in select * from sim_bots order by seed loop
    if random() < b.p_session or (slot = 0 and b.p_session >= 1) then
      begin perform sim_session(b, day, slot); exception when others then insert into sim_err(code,n) values ('SESSION:' || left(sqlerrm, 50), 1) on conflict (code) do update set n = sim_err.n + 1; end;
    end if;
  end loop;
  if slot = 2 and day % 7 = 0 then perform set_config('request.jwt.claim.sub', (select uid::text from sim_bots limit 1), true); perform sim_try('season', 'select v2_season_state()'); end if;
end $$;
