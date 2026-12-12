-- EMPIRE X 2.0 — 0122: قرارات رئاسية موسّعة مرتبطة بالوزارات والتوجه + تفويض الوزراء + تفعيل أثر التوجهات (دبلوماسية/أبحاث) + أعمال واستثمار + اقتصاد + أدوات إدارة.
-- لا حذف بيانات لاعبين. التراجع: rollback/rollback_0122.sql
begin;
alter table public.v2_decision_defs add column if not exists ministry text references public.v2_ministry_defs(code);
alter table public.v2_decision_defs add column if not exists avail_ind text check (avail_ind in ('satisfaction','stability','army_loyalty','prosperity'));
alter table public.v2_decision_defs add column if not exists avail_lt numeric;
alter table public.v2_decision_defs add column if not exists emergency boolean not null default false;
insert into public.v2_decision_defs (id, sector, name_ar, name_en, desc_ar, cooldown_s, ftue, options, ministry, emergency, avail_ind, avail_lt) values
('trade_fair','economy','معرض تجاري دولي','International trade fair','يعزز الإيرادات مؤقتًا ويرفع الازدهار.',43200,false,'[{"id":"std","label_ar":"معرض قياسي","label_en":"Standard","cost":{"gold":3000},"effects":[{"t":"mod.tax_mult","v":0.03,"dur_h":24},{"t":"ind.prosperity","v":2}]}]','fin',false,null,null),
('subsidy_farms','economy','دعم المنتجين','Producer subsidies','دعم للإنتاج مقابل ذهب.',43200,false,'[{"id":"std","label_ar":"دعم قياسي","label_en":"Standard","cost":{"gold":2500},"effects":[{"t":"mod.prod_mult","v":0.04,"dur_h":24},{"t":"ind.satisfaction","v":2}]}]','ind',false,null,null),
('health_campaign','development','حملة صحية وطنية','National health campaign','ترفع رضا الشعب.',43200,false,'[{"id":"std","label_ar":"حملة","label_en":"Campaign","cost":{"gold":2000},"effects":[{"t":"ind.satisfaction","v":5}]}]','hea',false,null,null),
('police_reform','governance','إصلاح الشرطة','Police reform','تعزز الاستقرار الداخلي.',43200,false,'[{"id":"std","label_ar":"إصلاح","label_en":"Reform","cost":{"gold":2500},"effects":[{"t":"ind.stability","v":5}]}]','int',false,null,null),
('edu_reform','development','إصلاح التعليم','Education reform','يرفع الازدهار تدريجيًا.',86400,false,'[{"id":"std","label_ar":"إصلاح","label_en":"Reform","cost":{"gold":3500},"effects":[{"t":"ind.prosperity","v":4},{"t":"ind.stability","v":1}]}]','edu',false,null,null),
('energy_grid','economy','تحديث شبكة الطاقة','Energy grid upgrade','يرفع الإنتاج لمدة أطول.',64800,false,'[{"id":"std","label_ar":"تحديث","label_en":"Upgrade","cost":{"gold":3000},"effects":[{"t":"mod.prod_mult","v":0.03,"dur_h":36}]}]','en',false,null,null),
('diplomatic_mission','governance','بعثة دبلوماسية','Diplomatic mission','تدعم الاستقرار والسمعة.',43200,false,'[{"id":"std","label_ar":"بعثة","label_en":"Mission","cost":{"gold":2500},"effects":[{"t":"ind.stability","v":3},{"t":"ind.prosperity","v":2}]}]','for',false,null,null),
('army_parade','defense','عرض عسكري','Military parade','يرفع ولاء الجيش ومعنويات الشعب.',43200,false,'[{"id":"std","label_ar":"عرض","label_en":"Parade","cost":{"gold":2000},"effects":[{"t":"ind.army_loyalty","v":6},{"t":"ind.satisfaction","v":2}]}]','def',false,null,null),
('emergency_relief','governance','إغاثة طارئة','Emergency relief','متاحة عند هبوط رضا الشعب دون 40.',86400,false,'[{"id":"std","label_ar":"إغاثة","label_en":"Relief","cost":{"gold":6000},"effects":[{"t":"ind.satisfaction","v":12},{"t":"ind.stability","v":6}]}]','hea',true,'satisfaction',40),
('martial_order','defense','أمر الطوارئ العسكري','Emergency military order','متاح عند هبوط الاستقرار دون 35: استقرار فوري مقابل رضا الشعب.',86400,false,'[{"id":"std","label_ar":"أمر طوارئ","label_en":"Order","cost":{"gold":3000},"effects":[{"t":"ind.stability","v":12},{"t":"ind.army_loyalty","v":6},{"t":"ind.satisfaction","v":-8}]}]','def',true,'stability',35)
on conflict (id) do nothing;
update public.v2_decision_defs set ministry = 'fin' where id in ('tax_raise','tax_cut') and ministry is null;
update public.v2_decision_defs set ministry = 'edu' where id = 'invest_education' and ministry is null;
update public.v2_decision_defs set ministry = 'def' where id = 'military_spending' and ministry is null;
update public.v2_decision_defs set ministry = 'hea' where id = 'public_festival' and ministry is null;

create table if not exists public.v2_pol_sector (pol text not null references public.v2_pol_defs(id), sector text not null, mult numeric not null check (mult between 0.5 and 1.5), primary key (pol, sector));
insert into public.v2_pol_sector values ('capi','economy',1.15),('capi','defense',0.95),('soc','development',1.15),('soc','economy',0.95),('mil','defense',1.2),('mil','development',0.9),('ind','economy',1.1),('tech','development',1.15),('env','development',1.1),('env','economy',0.95),('peace','governance',1.1),('peace','defense',0.85),('cons','governance',1.1) on conflict do nothing;
create table if not exists public.v2_deleg_defs (ministry text primary key references public.v2_ministry_defs(code), decision text not null references public.v2_decision_defs(id), option text not null);
insert into public.v2_deleg_defs values ('fin','trade_fair','std'),('ind','subsidy_farms','std'),('hea','health_campaign','std'),('int','police_reform','std'),('edu','edu_reform','std'),('en','energy_grid','std'),('for','diplomatic_mission','std'),('def','army_parade','std') on conflict do nothing;
create table if not exists public.v2_deleg (empire_id uuid not null references public.empires(id) on delete cascade, ministry text not null references public.v2_ministry_defs(code), last_run timestamptz, runs int not null default 0, primary key (empire_id, ministry));
create table if not exists public.v2_biz_defs (code text primary key, ord int not null, icon text not null, name_ar text not null, name_en text not null, base_cost numeric not null check (base_cost > 0), inc_h numeric not null check (inc_h >= 0), hq_min int not null default 1, enabled boolean not null default true);
create table if not exists public.v2_biz (empire_id uuid not null references public.empires(id) on delete cascade, code text not null references public.v2_biz_defs(code), level int not null default 0 check (level between 0 and 10), last_claim timestamptz not null default now(), primary key (empire_id, code));
insert into public.v2_biz_defs values ('retail',1,'🛒','التجزئة','Retail',4000,160,1,true),('agri',2,'🌾','الزراعة التجارية','Agribusiness',6000,260,2,true),('shipping',3,'🚢','الشحن والتجارة','Shipping',9000,420,3,true),('bank',4,'🏦','الخدمات المصرفية','Banking',14000,650,4,true),('tech',5,'💻','شركات التقنية','Technology',20000,950,5,true) on conflict do nothing;
do $$ declare t text; begin
 foreach t in array array['v2_pol_sector','v2_deleg_defs','v2_deleg','v2_biz_defs','v2_biz'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); execute format('grant select on public.%I to authenticated', t); end loop;
 create policy v2_ps_r on public.v2_pol_sector for select to authenticated using (true);
 create policy v2_dd_r on public.v2_deleg_defs for select to authenticated using (true);
 create policy v2_dl_r on public.v2_deleg for select to authenticated using (empire_id = public.v2_my_empire());
 create policy v2_bd_r on public.v2_biz_defs for select to authenticated using (true);
 create policy v2_bz_r on public.v2_biz for select to authenticated using (empire_id = public.v2_my_empire());
end $$;
insert into public.game_settings (key, value) values ('v2.biz_cap_h','12'),('v2.deleg_fee_pct','0.1'),('v2.deleg_mult','0.85') on conflict (key) do nothing;
insert into public.v2_setting_bounds (key, lo, hi, grp, note) values ('v2.biz_cap_h',1,48,'business','أقصى ساعات تراكم دخل الأعمال'),('v2.deleg_fee_pct',0,0.5,'decisions','رسوم التفويض من تكلفة القرار'),('v2.deleg_mult',0.3,1,'decisions','معامل فعالية القرار المفوَّض') on conflict (key) do nothing;

-- ===== محرك القرارات بمعامل (الوزير × التوجه × التفويض) =====
create or replace function public.v2_decision_run(p_empire uuid, p_decision text, p_option text, p_apply boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d v2_decision_defs; o jsonb; e jsonb; s empire_state; last_at timestamptz; k text; v numeric; t text; val numeric; cur numeric; nxt numeric;
        preview jsonb := '[]'; cost jsonb; cap numeric; dur numeric; dir text; mult numeric := coalesce(nullif(current_setting('v2.dec_mult', true), ''), '1')::numeric;
begin
  select * into d from v2_decision_defs where id = p_decision and enabled;
  if not found then raise exception 'DECISION_UNKNOWN'; end if;
  select x into o from jsonb_array_elements(d.options) x where x ->> 'id' = p_option;
  if o is null then raise exception 'OPTION_UNKNOWN'; end if;
  select * into s from empire_state where empire_id = p_empire;
  select max(created_at) into last_at from v2_decision_log where empire_id = p_empire and decision_id = p_decision;
  if last_at is not null and (d.cooldown_s is null or now() < last_at + make_interval(secs => d.cooldown_s)) then raise exception 'COOLDOWN'; end if;
  if s.protection_state = 'revoked' then raise exception 'NOT_ALLOWED'; end if;
  cost := coalesce(o -> 'cost', '{}');
  for k, v in select key, value::numeric from jsonb_each_text(cost) loop
    if (select amount from empire_resources where empire_id = p_empire and res_code = k) < v then raise exception 'INSUFFICIENT_%', upper(k); end if;
    preview := preview || jsonb_build_object('t', 'res.' || k, 'before', (select floor(amount) from empire_resources where empire_id = p_empire and res_code = k), 'delta', -v);
    if p_apply then update empire_resources set amount = amount - v where empire_id = p_empire and res_code = k; end if;
  end loop;
  for e in select * from jsonb_array_elements(o -> 'effects') loop
    t := e ->> 't'; val := (e ->> 'v')::numeric; val := case when val > 0 then val * mult else val / mult end;
    if t like 'ind.%' then
      k := substr(t, 5);
      if k = 'tax_rate' then
        cur := s.tax_rate; nxt := least(0.35, greatest(0.05, cur + val));
        if p_apply then update empire_state set tax_rate = nxt where empire_id = p_empire; end if;
      elsif k in ('satisfaction','stability','army_loyalty','prosperity') then
        execute format('select %I from empire_state where empire_id = $1', k) into cur using p_empire;
        nxt := least(100, greatest(0, cur + least(15, greatest(-15, val))));
        if p_apply then execute format('update empire_state set %I = $2 where empire_id = $1', k) using p_empire, nxt; end if;
      else raise exception 'EFFECT_TARGET_INVALID'; end if;
      preview := preview || jsonb_build_object('t', t, 'before', cur, 'after', nxt);
    elsif t like 'res.%' then
      k := substr(t, 5);
      select amount into cur from empire_resources where empire_id = p_empire and res_code = k;
      cap := v2_cap(p_empire, k);
      nxt := case when cap is null then cur + val else greatest(0, case when val > 0 then greatest(cur, least(cap, cur + val)) else cur + val end) end;
      if p_apply then update empire_resources set amount = nxt where empire_id = p_empire and res_code = k; end if;
      preview := preview || jsonb_build_object('t', t, 'before', floor(cur), 'after', floor(nxt));
    elsif t in ('mod.prod_mult','mod.tax_mult') then
      dur := coalesce((e ->> 'dur_h')::numeric, 24);
      if p_apply then insert into v2_effect_instances (empire_id, target, value, source, expires_at)
        values (p_empire, t, val, 'decision:' || p_decision, now() + make_interval(hours => dur::int)); end if;
      preview := preview || jsonb_build_object('t', t, 'value', val, 'hours', dur);
    else raise exception 'EFFECT_TARGET_INVALID'; end if;
  end loop;
  dir := o ->> 'dir';
  if p_apply then
    if dir is not null then update empire_state set direction = dir where empire_id = p_empire; end if;
    insert into v2_decision_log (empire_id, decision_id, option_id, applied) values (p_empire, p_decision, p_option, preview);
  end if;
  return jsonb_build_object('decision', p_decision, 'option', p_option, 'effects', preview);
end $$;

revoke all on function public.v2_decision_run(uuid, text, text, boolean) from public, anon, authenticated;

create or replace function public.v2_dec_mult(p_empire uuid, p_decision text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare d v2_decision_defs; c v2_cabinet; pm numeric := 1; mm numeric := 1; pl text;
begin
 select * into d from v2_decision_defs where id = p_decision;
 if d.ministry is not null then select * into c from v2_cabinet where empire_id = p_empire and ministry = d.ministry; mm := case when c.empire_id is null then 0.6 else 0.75 + c.comp / 200.0 end; end if;
 select pol into pl from v2_gov where empire_id = p_empire;
 if pl is not null then select coalesce(mult, 1) into pm from v2_pol_sector where pol = pl and sector = d.sector; pm := coalesce(pm, 1); end if;
 return jsonb_build_object('minister', round(mm, 3), 'pol', round(pm, 3), 'total', round(least(1.5, greatest(0.5, mm * pm)), 3));
end $$;
revoke all on function public.v2_dec_mult(uuid, text) from public, anon, authenticated;
create or replace function public.v2_dec_avail(p_empire uuid, p_decision text) returns boolean language plpgsql stable security definer set search_path = public as $$
declare d v2_decision_defs; cur numeric;
begin select * into d from v2_decision_defs where id = p_decision; if d.avail_ind is null then return true; end if;
 execute format('select %I from empire_state where empire_id = $1', d.avail_ind) into cur using p_empire; return cur < d.avail_lt; end $$;
revoke all on function public.v2_dec_avail(uuid, text) from public, anon, authenticated;

create or replace function public.v2_decide(p_decision text, p_option text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; m jsonb; d v2_decision_defs;
begin
 select * into uid, eid, cached from v2_fin_idem('decide', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_decision_defs where id = p_decision and enabled and not ftue; if not found then raise exception 'DECISION_UNKNOWN'; end if;
 if not v2_dec_avail(eid, p_decision) then raise exception 'NOT_AVAILABLE'; end if;
 m := v2_dec_mult(eid, p_decision);
 perform set_config('v2.dec_mult', (m ->> 'total'), true);
 out := v2_decision_run(eid, p_decision, p_option, true) || jsonb_build_object('mult', m);
 perform set_config('v2.dec_mult', '1', true);
 insert into v2_gov_log (empire_id, kind, detail) values (eid, 'decision', jsonb_build_object('d', p_decision, 'o', p_option, 'm', m ->> 'total'));
 insert into v2_idem values (uid, 'decide', p_idem, out); return out;
end $$;

-- ===== التفويض =====
create or replace function public.v2_deleg_run(p_empire uuid) returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; m jsonb; fee numeric; c numeric; dm numeric := v2_num('v2.deleg_mult', 0.85); o jsonb;
begin
 for r in select dl.ministry, dd.decision, dd.option, dl.last_run from v2_deleg dl join v2_deleg_defs dd on dd.ministry = dl.ministry where dl.empire_id = p_empire loop
  if r.last_run is not null and r.last_run > now() - interval '24 hours' then continue; end if;
  if not exists (select 1 from v2_cabinet where empire_id = p_empire and ministry = r.ministry and loy >= 30) then continue; end if;
  if not v2_dec_avail(p_empire, r.decision) then continue; end if;
  begin
   m := v2_dec_mult(p_empire, r.decision);
   select coalesce((x ->> 'gold')::numeric, 0) into c from (select (select x -> 'cost' from jsonb_array_elements(options) x where x ->> 'id' = r.option) x from v2_decision_defs where id = r.decision) q;
   fee := ceil(c * v2_num('v2.deleg_fee_pct', 0.1)); perform v2_gov_pay(p_empire, fee);
   perform set_config('v2.dec_mult', least(1.5, (m ->> 'total')::numeric * dm)::text, true);
   perform v2_decision_run(p_empire, r.decision, r.option, true); perform set_config('v2.dec_mult', '1', true);
   update v2_deleg set last_run = now(), runs = runs + 1 where empire_id = p_empire and ministry = r.ministry; n := n + 1;
   insert into v2_gov_log (empire_id, kind, detail) values (p_empire, 'deleg', jsonb_build_object('min', r.ministry, 'd', r.decision));
  exception when others then perform set_config('v2.dec_mult', '1', true);
  end;
 end loop;
 return n;
end $$;
revoke all on function public.v2_deleg_run(uuid) from public, anon, authenticated;
create or replace function public.v2_deleg_set(p_min text, p_on boolean, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb;
begin
 select * into uid, eid, cached from v2_fin_idem('deleg_set', p_idem); if cached is not null then return cached; end if;
 if not exists (select 1 from v2_deleg_defs where ministry = p_min) then raise exception 'MINISTRY_UNKNOWN'; end if;
 if p_on then
  if not exists (select 1 from v2_cabinet where empire_id = eid and ministry = p_min and loy >= 40) then raise exception 'NO_MINISTER'; end if;
  insert into v2_deleg (empire_id, ministry, last_run) values (eid, p_min, now()) on conflict (empire_id, ministry) do nothing;
 else delete from v2_deleg where empire_id = eid and ministry = p_min; end if;
 out := jsonb_build_object('ok', true, 'on', p_on); insert into v2_idem values (uid, 'deleg_set', p_idem, out); return out;
end $$;

create or replace function public.v2_decisions_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); g v2_gov;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 perform 1 from empire_state where empire_id = eid for update; perform v2_settle_at(eid, now()); perform v2_gov_settle(eid);
 perform v2_deleg_run(eid);
 select * into g from v2_gov where empire_id = eid;
 return jsonb_build_object('pol', g.pol, 'gold', (select floor(amount) from empire_resources where empire_id = eid and res_code = 'gold'),
  'items', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'sector', d.sector, 'name_ar', d.name_ar, 'name_en', d.name_en, 'desc_ar', d.desc_ar, 'ministry', d.ministry, 'emergency', d.emergency, 'avail', v2_dec_avail(eid, d.id),
     'cd_left', greatest(0, coalesce(extract(epoch from ((select max(created_at) from v2_decision_log l where l.empire_id = eid and l.decision_id = d.id) + make_interval(secs => coalesce(d.cooldown_s, 0)) - now())), 0))::int,
     'once_done', d.cooldown_s is null and exists (select 1 from v2_decision_log l where l.empire_id = eid and l.decision_id = d.id),
     'mult', v2_dec_mult(eid, d.id), 'options', d.options, 'delegated', exists (select 1 from v2_deleg dl join v2_deleg_defs dd on dd.ministry = dl.ministry where dl.empire_id = eid and dd.decision = d.id)) order by d.emergency, d.sector, d.id), '[]'::jsonb)
    from v2_decision_defs d where d.enabled and not d.ftue),
  'deleg', (select coalesce(jsonb_agg(jsonb_build_object('ministry', m.code, 'icon', m.icon, 'name_ar', m.name_ar, 'name_en', m.name_en, 'decision', dd.decision, 'on', dl.empire_id is not null, 'runs', coalesce(dl.runs, 0), 'last_run', dl.last_run,
     'minister', (select jsonb_build_object('name', c.name, 'comp', c.comp, 'loy', c.loy) from v2_cabinet c where c.empire_id = eid and c.ministry = m.code)) order by m.ord), '[]'::jsonb)
    from v2_ministry_defs m join v2_deleg_defs dd on dd.ministry = m.code left join v2_deleg dl on dl.empire_id = eid and dl.ministry = m.code));
end $$;

-- ===== أثر التوجهات على الدبلوماسية والأبحاث =====
create or replace function public.v2_rel_add(p_x uuid, p_y uuid, p_d numeric) returns void language plpgsql security definer set search_path = public as $$
declare d numeric := p_d;
begin
 if d > 0 and exists (select 1 from v2_gov where empire_id in (p_x, p_y) and pol = 'peace') then d := d * 1.2; end if;
 insert into v2_rel (a, b, score) values (least(p_x, p_y), greatest(p_x, p_y), least(100, greatest(-100, d))) on conflict (a, b) do update set score = least(100, greatest(-100, v2_rel.score + d));
end $$;
create or replace function public.v2_rp_rate(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select (5 + 3 * coalesce((select (bud ->> 'rsch')::numeric from v2_fin where empire_id = p_empire), 5)
    + 4 * v2_infra_lvl(p_empire, 'edu') + 3 * v2_infra_lvl(p_empire, 'tele')
    + case when exists (select 1 from v2_projects where empire_id = p_empire and proj = 'natuniv' and state = 'done') then 10 else 0 end)
    * case when exists (select 1 from v2_gov where empire_id = p_empire and pol = 'tech') then 1.2 else 1 end $$;

-- ===== الأعمال والاستثمار + الاقتصاد =====
create or replace function public.v2_biz_rate(p_empire uuid) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(b.level * d.inc_h), 0) * (0.6 + coalesce((select prosperity from empire_state where empire_id = p_empire), 50) / 250.0 + coalesce((select stability from empire_state where empire_id = p_empire), 50) / 500.0)
   * (1 + least(0.3, greatest(-0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.tax_mult' and expires_at > now()), 0))))
  from v2_biz b join v2_biz_defs d on d.code = b.code where b.empire_id = p_empire and d.enabled $$;
create or replace function public.v2_biz_collect(p_empire uuid) returns numeric language plpgsql security definer set search_path = public as $$
declare lc timestamptz; h numeric; amt numeric;
begin
 select min(last_claim) into lc from v2_biz where empire_id = p_empire; if lc is null then return 0; end if;
 h := least(v2_num('v2.biz_cap_h', 12), extract(epoch from (now() - lc)) / 3600);
 amt := floor(v2_biz_rate(p_empire) * h); if amt > 0 then perform v2_ind_gold(p_empire, amt); end if;
 update v2_biz set last_claim = now() where empire_id = p_empire; return amt;
end $$;
revoke all on function public.v2_biz_rate(uuid), public.v2_biz_collect(uuid) from public, anon, authenticated;
create or replace function public.v2_biz_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); lc timestamptz; h numeric; hq int;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 select hq_level into hq from empire_state where empire_id = eid; select min(last_claim) into lc from v2_biz where empire_id = eid;
 h := case when lc is null then 0 else least(v2_num('v2.biz_cap_h', 12), extract(epoch from (now() - lc)) / 3600) end;
 return jsonb_build_object('rate_h', floor(v2_biz_rate(eid)), 'pending', floor(v2_biz_rate(eid) * h), 'cap_h', v2_num('v2.biz_cap_h', 12), 'hq', hq,
  'items', (select jsonb_agg(jsonb_build_object('code', d.code, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en, 'level', coalesce(b.level, 0), 'hq_min', d.hq_min, 'inc_h', d.inc_h,
     'cost', ceil(d.base_cost * power(1.6, coalesce(b.level, 0)))) order by d.ord) from v2_biz_defs d left join v2_biz b on b.code = d.code and b.empire_id = eid where d.enabled));
end $$;
create or replace function public.v2_biz_up(p_code text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; d v2_biz_defs; lvl int; hq int; cost numeric;
begin
 select * into uid, eid, cached from v2_fin_idem('biz_up', p_idem); if cached is not null then return cached; end if;
 select * into d from v2_biz_defs where code = p_code and enabled; if not found then raise exception 'BIZ_UNKNOWN'; end if;
 select hq_level into hq from empire_state where empire_id = eid; if hq < d.hq_min then raise exception 'HQ_TOO_LOW'; end if;
 perform v2_biz_collect(eid);
 select coalesce(level, 0) into lvl from v2_biz where empire_id = eid and code = p_code; lvl := coalesce(lvl, 0); if lvl >= 10 then raise exception 'MAX_LEVEL'; end if;
 cost := ceil(d.base_cost * power(1.6, lvl)); perform v2_gov_pay(eid, cost);
 insert into v2_biz (empire_id, code, level) values (eid, p_code, 1) on conflict (empire_id, code) do update set level = v2_biz.level + 1;
 perform v2_ind_add(eid, 'prosperity', 0.3);
 out := jsonb_build_object('ok', true, 'level', lvl + 1); insert into v2_idem values (uid, 'biz_up', p_idem, out); return out;
end $$;
create or replace function public.v2_biz_claim(p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb; amt numeric;
begin
 select * into uid, eid, cached from v2_fin_idem('biz_claim', p_idem); if cached is not null then return cached; end if;
 amt := v2_biz_collect(eid); if amt <= 0 then raise exception 'NOTHING_TO_CLAIM'; end if;
 out := jsonb_build_object('ok', true, 'gold', amt); insert into v2_idem values (uid, 'biz_claim', p_idem, out); return out;
end $$;
create or replace function public.v2_econ_state() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; s empire_state;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if; if eid is null then raise exception 'NO_EMPIRE'; end if;
 select server_id into sv from empires where id = eid; select * into s from empire_state where empire_id = eid;
 return jsonb_build_object('tax_rate', s.tax_rate, 'satisfaction', s.satisfaction, 'stability', s.stability, 'prosperity', s.prosperity,
  'biz_h', floor(v2_biz_rate(eid)), 'tour_h', floor(v2_tour_rate(eid)),
  'mods', jsonb_build_object('tax', coalesce((select sum(value) from v2_effect_instances where empire_id = eid and target = 'mod.tax_mult' and expires_at > now()), 0), 'prod', coalesce((select sum(value) from v2_effect_instances where empire_id = eid and target = 'mod.prod_mult' and expires_at > now()), 0)),
  'market', (select coalesce(jsonb_agg(jsonb_build_object('res', r.res, 'open_qty', coalesce(o.q, 0), 'open_n', coalesce(o.c, 0), 'avg_price', round(coalesce(o.p, 0), 2), 'sold_24h', coalesce(x.q, 0)) order by r.res), '[]'::jsonb)
    from (values ('food'), ('wood'), ('stone'), ('iron')) r(res)
    left join (select res, sum(n) q, count(*) c, avg(price_gold::numeric / n) p from v2_trade_offers where server_id = sv and status = 'open' group by res) o on o.res = r.res
    left join (select res, sum(n) q from v2_trade_offers where server_id = sv and status = 'sold' and closed_at > now() - interval '24 hours' group by res) x on x.res = r.res));
end $$;

create or replace function public.v2_admin_content_set(p_table text, p_key text, p_patch jsonb, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; cols text[]; kcol text; k text; v jsonb; sets text[] := '{}'; n int; before jsonb;
begin
 m := _admin_require(case when p_table in ('v2_wev_defs','v2_ach_defs','v2_periodic_defs','v2_biz_defs') then 'events.edit' else 'economy.settings' end); perform _admin_reason(p_reason);
 cols := case p_table
  when 'v2_wev_defs' then array['name_ar','name_en','desc_ar','value','hours','resp_gold','weight','enabled','ind_delta']
  when 'v2_ach_defs' then array['name_ar','name_en','tiers','rewards','enabled']
  when 'v2_periodic_defs' then array['name_ar','name_en','gte','reward','enabled']
  when 'v2_lm_defs' then array['name_ar','name_en','desc_ar','base_cost','hq_min','inc_h']
  when 'v2_org_defs' then array['name_ar','name_en','desc_ar','fee']
  when 'v2_biz_defs' then array['name_ar','name_en','base_cost','inc_h','hq_min']
  else null end;
 if cols is null then raise exception 'KIND_INVALID'; end if; kcol := 'code';
 for k, v in select * from jsonb_each(p_patch) loop
  if not (k = any (cols)) then raise exception 'COLUMN_NOT_ALLOWED'; end if;
  sets := sets || format('%I = (select (jsonb_populate_record(null::public.%I, jsonb_build_object(%L, %L::jsonb))).%I)', k, p_table, k, v::text, k);
 end loop;
 if array_length(sets, 1) is null then raise exception 'KIND_INVALID'; end if;
 execute format('select to_jsonb(t) from public.%I t where code = $1', p_table) into before using p_key; if before is null then raise exception 'NOT_FOUND'; end if;
 execute format('update public.%I set %s where code = $1', p_table, array_to_string(sets, ', ')) using p_key; get diagnostics n = row_count;
 perform _admin_audit('v2.content.set', p_table, p_key, before, p_patch, p_reason); return jsonb_build_object('ok', true, 'rows', n);
end $$;

create or replace function public.v2_admin_wev_spawn(p_server uuid, p_code text, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; wid bigint;
begin m := _admin_require('events.create'); perform _admin_reason(p_reason);
 if not exists (select 1 from servers s where s.id = p_server) then raise exception 'NOT_FOUND'; end if;
 update v2_wev set ends_at = now() where server_id = p_server and ends_at > now();
 wid := v2_wev_spawn(p_server, p_code); perform _admin_audit('v2.wev.spawn', 'server', p_server::text, null, jsonb_build_object('code', p_code, 'id', wid), p_reason); return jsonb_build_object('id', wid); end $$;
create or replace function public.v2_admin_overview() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members;
begin m := _admin_require('economy.settings');
 return jsonb_build_object('empires', (select count(*) from empires), 'wev_active', (select count(*) from v2_wev where ends_at > now()), 'wev_total', (select count(*) from v2_wev), 'wev_resp', (select count(*) from v2_wev_resp),
  'sport_today', (select count(*) from v2_sport_log where at > now() - interval '24 hours'), 'ops_today', (select count(*) from v2_ops where at > now() - interval '24 hours'), 'sanctions_active', (select count(*) from v2_sanctions where active and expires_at > now()),
  'org_members', (select count(*) from v2_org_members), 'motions_open', (select count(*) from v2_org_motions where status = 'open'), 'ach_claims', (select count(*) from v2_ach), 'season_awards', (select count(*) from v2_season_awards),
  'landmark_levels', (select coalesce(sum(level), 0) from v2_lm), 'riots', (select count(*) from v2_secx where unrest > 60),
  'decisions_24h', (select count(*) from v2_decision_log where created_at > now() - interval '24 hours'), 'deleg_on', (select count(*) from v2_deleg), 'biz_levels', (select coalesce(sum(level), 0) from v2_biz),
  'purchases_24h', (select count(*) from v2_purchases where created_at > now() - interval '24 hours' and status = 'paid'), 'reports_open', (select count(*) from reports where status = 'open'),
  'wev_defs', (select coalesce(jsonb_agg(to_jsonb(d) order by d.code), '[]') from v2_wev_defs d),
  'ach_defs', (select coalesce(jsonb_agg(to_jsonb(d) order by d.ord), '[]') from v2_ach_defs d),
  'periodic_defs', (select coalesce(jsonb_agg(to_jsonb(d) order by d.kind, d.code), '[]') from v2_periodic_defs d),
  'biz_defs', (select coalesce(jsonb_agg(to_jsonb(d) order by d.ord), '[]') from v2_biz_defs d)); end $$;

do $$ declare f text; begin
 foreach f in array array['v2_dec_mult(uuid,text)','v2_dec_avail(uuid,text)','v2_deleg_run(uuid)','v2_biz_rate(uuid)','v2_biz_collect(uuid)'] loop execute format('revoke all on function public.%s from public, anon, authenticated', f); end loop;
 foreach f in array array['v2_decide(text,text,text)','v2_deleg_set(text,boolean,text)','v2_decisions_state()','v2_biz_state()','v2_biz_up(text,text)','v2_biz_claim(text)','v2_econ_state()','v2_admin_content_set(text,text,jsonb,text)','v2_admin_overview()','v2_admin_wev_spawn(uuid,text,text)'] loop
  execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f); end loop;
end $$;
commit;
