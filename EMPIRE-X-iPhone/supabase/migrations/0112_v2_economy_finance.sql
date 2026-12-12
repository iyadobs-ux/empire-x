-- EMPIRE X 2.0 — 0112: الاقتصاد والمالية (بنك مركزي، ميزانية، سندات/ديون، صندوق سيادي، سجل مالي)
-- لا يحذف أي بيانات قائمة. التراجع: supabase/rollback/rollback_0112.sql
begin;

create table if not exists public.v2_fin (
  empire_id uuid primary key references public.empires(id) on delete cascade,
  rate numeric not null default 5 check (rate between 0 and 15),
  infl numeric not null default 3, cur numeric not null default 100,
  swf numeric not null default 0 check (swf >= 0), arrears numeric not null default 0 check (arrears >= 0), inv_pen numeric not null default 0,
  bud jsonb not null default '{"health":20,"edu":15,"def":25,"infra":10,"sec":10,"rsch":5,"soc":5}',
  rate_at timestamptz, settled_at timestamptz not null default now());
create table if not exists public.v2_bonds (
  id uuid primary key default gen_random_uuid(), empire_id uuid not null references public.empires(id) on delete cascade,
  amt numeric not null check (amt > 0), rate numeric not null, issued_at timestamptz not null default now(), until timestamptz not null,
  state text not null default 'active' check (state in ('active','repaid','defaulted')));
create index if not exists v2_bonds_idx on public.v2_bonds (empire_id, state);
create table if not exists public.v2_fin_hist (
  id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, at timestamptz not null default now(),
  income numeric not null, expense numeric not null, infl numeric not null, cur numeric not null, rate numeric not null);
create index if not exists v2_fin_hist_idx on public.v2_fin_hist (empire_id, id desc);

do $$ declare t text; begin
  foreach t in array array['v2_fin','v2_bonds','v2_fin_hist'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy %I on public.%I for select to authenticated using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()))', t || '_own', t);
  end loop;
end $$;

insert into public.game_settings (key, value) values ('v2.bank_cooldown_min','15'),('v2.budget_cap','90'),('v2.expense_ratio','0.45'),('v2.bond_cap_per_hq','25000'),('v2.bond_hours','48')
on conflict (key) do nothing;

create or replace function public.v2_fin_ensure(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
begin insert into v2_fin (empire_id) values (p_empire) on conflict do nothing; end $$;

create or replace function public.v2_fin_income(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select s.pop * s.tax_rate * v2_num('v2.tax_gold_per_capita_h', 0.5) * (0.5 + 0.5 * s.stability / 100)
    * (1 + least(0.3, coalesce((select sum(value) from v2_effect_instances where empire_id = p_empire and target = 'mod.tax_mult' and expires_at > now()), 0)))
  from empire_state s where s.empire_id = p_empire
$$;

create or replace function public.v2_fin_spend_pct(p_bud jsonb) returns numeric
language sql immutable as $$ select coalesce(sum(v::numeric), 0) from jsonb_each_text(p_bud) as x(k, v) $$;

create or replace function public.v2_debt_total(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select sum(amt) from v2_bonds where empire_id = p_empire and state = 'active'), 0) + coalesce((select arrears from v2_fin where empire_id = p_empire), 0)
$$;

create or replace function public.v2_inv_pen(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select least(20, round(v2_debt_total(p_empire) / 5000) + case when coalesce((select arrears from v2_fin where empire_id = p_empire), 0) > 0 then 5 else 0 end)
$$;

-- تسوية مالية كسولة (كل ساعة مكتملة، حتى 48): دخل/مصروف الميزانية، فوائد السندات، استحقاقها، الصندوق السيادي، التضخم والعملة، أثر المؤشرات
create or replace function public.v2_fin_settle(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare f v2_fin; s empire_state; h int; inc numeric; exp numeric; gold numeric; pct numeric; tgt numeric; k numeric; b record; pay numeric; short numeric := 0; i int; y numeric; tax numeric;
        dsat numeric; dstab numeric; dpro numeric; dloy numeric; bd jsonb; ints numeric; debt numeric;
begin
  perform v2_fin_ensure(p_empire);
  select * into f from v2_fin where empire_id = p_empire for update;
  select * into s from empire_state where empire_id = p_empire;
  h := least(48, floor(extract(epoch from (now() - f.settled_at)) / 3600))::int;
  if h >= 1 then
    bd := f.bud; tax := s.tax_rate * 100; pct := v2_fin_spend_pct(bd);
    inc := v2_fin_income(p_empire); exp := inc * pct / 100 * v2_num('v2.expense_ratio', 0.45);
    select amount into gold from empire_resources where empire_id = p_empire and res_code = 'gold';
    ints := coalesce((select sum(amt * (rate + 2) / 10000) from v2_bonds where empire_id = p_empire and state = 'active'), 0);
    -- مدفوعات الساعات (المصروف + الفوائد) تُخصم من الذهب؛ أي عجز يتحول متأخرات
    pay := (exp + ints) * h;
    if gold >= pay then gold := gold - pay; else short := pay - gold; gold := 0; end if;
    -- سداد المتأخرات من الفائض
    if f.arrears > 0 and gold > 0 then y := least(gold, f.arrears); gold := gold - y; f.arrears := f.arrears - y; end if;
    f.arrears := f.arrears + short;
    -- استحقاق السندات
    for b in select * from v2_bonds where empire_id = p_empire and state = 'active' and until <= now() for update loop
      if gold >= b.amt then gold := gold - b.amt; update v2_bonds set state = 'repaid' where id = b.id;
      else f.arrears := f.arrears + b.amt; update v2_bonds set state = 'defaulted' where id = b.id; end if;
    end loop;
    update empire_resources set amount = gold where empire_id = p_empire and res_code = 'gold';
    -- الصندوق السيادي: عائد ساعي متوسطه 0.15% يتحرك حتميًا مع اتجاه السوق
    for i in 1..h loop
      y := 0.0015 + ((abs(hashtextextended(p_empire::text || (floor(extract(epoch from f.settled_at) / 3600) + i)::text, 3)) % 21) - 10) * 0.0001;
      f.swf := f.swf * (1 + y);
    end loop;
    -- التضخم والعملة
    debt := v2_debt_total(p_empire) + (f.arrears - (select arrears from v2_fin where empire_id = p_empire));
    tgt := greatest(0, least(15, 2 + (5 - f.rate) * 0.5 + debt / 20000)); k := 1 - power(0.9, h); f.infl := f.infl + (tgt - f.infl) * k;
    tgt := greatest(60, least(140, 100 + (f.rate - 5) * 3 - debt / 10000)); f.cur := f.cur + (tgt - f.cur) * k;
    -- أثر الميزانية والتضخم على المؤشرات (انجراف ساعي)
    dsat := 0.08 * greatest(-1.5/0.08, least(1.5/0.08, (coalesce((bd->>'health')::numeric,20) - 20) * .4 + (coalesce((bd->>'edu')::numeric,15) - 15) * .2 + (coalesce((bd->>'soc')::numeric,5) - 5) * .5 - (tax - 15)))
            - greatest(0, f.infl - 5) * 0.3 - case when f.arrears > 0 then 0.3 else 0 end;
    dstab := 0.08 * ((coalesce((bd->>'sec')::numeric,10) - 10) * .5 - greatest(0, tax - 30) * 2);
    dpro := 0.05 * ((coalesce((bd->>'edu')::numeric,15) - 15) * .5 + (coalesce((bd->>'infra')::numeric,10) - 10) * .6);
    dloy := 0.05 * (coalesce((bd->>'def')::numeric,25) - 25) * .4;
    perform v2_ind_add(p_empire, 'satisfaction', dsat * h); perform v2_ind_add(p_empire, 'stability', dstab * h);
    perform v2_ind_add(p_empire, 'prosperity', dpro * h); perform v2_ind_add(p_empire, 'army_loyalty', dloy * h);
    f.inv_pen := 0;
    update v2_fin set swf = f.swf, arrears = f.arrears, infl = f.infl, cur = f.cur, inv_pen = f.inv_pen, settled_at = f.settled_at + make_interval(hours => h) where empire_id = p_empire;
    insert into v2_fin_hist (empire_id, income, expense, infl, cur, rate) values (p_empire, round(inc), round(exp + ints), round(f.infl, 2), round(f.cur, 1), f.rate);
    delete from v2_fin_hist where empire_id = p_empire and id not in (select id from v2_fin_hist where empire_id = p_empire order by id desc limit 48);
  end if;
  -- تأثيرات دائمة تتبع الفائدة والعملة والبنية التحتية
  select * into f from v2_fin where empire_id = p_empire;
  delete from v2_effect_instances where empire_id = p_empire and source in ('fin:rate', 'fin:cur', 'fin:infra');
  insert into v2_effect_instances (empire_id, target, value, source, expires_at) values
    (p_empire, 'mod.prod_mult', greatest(-0.03, least(0.03, (5 - f.rate) * 0.006)), 'fin:rate', now() + interval '3650 days'),
    (p_empire, 'mod.tax_mult', greatest(-0.02, least(0.02, (100 - f.cur) * 0.001)), 'fin:cur', now() + interval '3650 days'),
    (p_empire, 'mod.prod_mult', greatest(-0.02, least(0.02, (coalesce((f.bud->>'infra')::numeric, 10) - 10) * 0.002)), 'fin:infra', now() + interval '3650 days');
end $$;

create or replace function public.v2_gov_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); g v2_gov; s empire_state; out jsonb;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); perform v2_fin_settle(eid);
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
        'investor_conf', round(greatest(0, least(100, 50 + g.inv_adj + s.prosperity * 0.2 - v2_inv_pen(eid)))),
        'satisfaction', round(s.satisfaction), 'stability', round(s.stability), 'army_loyalty', round(s.army_loyalty), 'prosperity', round(s.prosperity), 'tax_rate', s.tax_rate,
        'strike_until', case when g.strike_until > now() then g.strike_until end),
    'campaigns', (select jsonb_agg(jsonb_build_object('id', c.id, 'icon', c.icon, 'name_ar', c.name_ar, 'name_en', c.name_en, 'gain_ar', c.gain_ar, 'cost', c.cost,
        'eff', v2_camp_eff(eid, c.id)) order by c.ord) from v2_camp_defs c),
    'media', (select jsonb_agg(jsonb_build_object('inst', m.inst, 'level', m.level, 'cost', round(1000 * power(1.5, m.level))) order by m.inst) from v2_media_levels m where m.empire_id = eid),
    'fin', (select jsonb_build_object('rate', f.rate, 'infl', round(f.infl, 1), 'cur', round(f.cur, 1)) from v2_fin f where f.empire_id = eid),
    'log', (select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'detail', x.detail, 'at', x.created_at)), '[]') from (select * from v2_gov_log where empire_id = eid order by id desc limit 15) x));
  return out;
end $$;

create or replace function public.v2_fin_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); f v2_fin; s empire_state; inc numeric; pct numeric; cap numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); perform v2_fin_settle(eid);
  select * into f from v2_fin where empire_id = eid; select * into s from empire_state where empire_id = eid;
  inc := v2_fin_income(eid); pct := v2_fin_spend_pct(f.bud);
  cap := v2_num('v2.bond_cap_per_hq', 25000) * s.hq_level - coalesce((select sum(amt) from v2_bonds where empire_id = eid and state = 'active'), 0);
  return jsonb_build_object('server_time', now(), 'rate', f.rate, 'infl', round(f.infl, 1), 'cur', round(f.cur, 1), 'tax', round(s.tax_rate * 100),
    'bud', f.bud, 'budget_cap', v2_num('v2.budget_cap', 90), 'spend_pct', pct, 'income_h', round(inc), 'expense_h', round(inc * pct / 100 * v2_num('v2.expense_ratio', 0.45)),
    'bond_interest_h', round(coalesce((select sum(amt * (rate + 2) / 10000) from v2_bonds where empire_id = eid and state = 'active'), 0), 1),
    'swf', round(f.swf), 'arrears', round(f.arrears), 'debt', round(v2_debt_total(eid)), 'inv_pen', v2_inv_pen(eid), 'bond_cap', greatest(0, round(cap)),
    'bond_rate', f.rate + 2, 'next_rate_change', coalesce(f.rate_at + make_interval(mins => v2_num('v2.bank_cooldown_min', 15)::int), now()),
    'bonds', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'amt', b.amt, 'rate', b.rate, 'until', b.until, 'state', b.state) order by b.issued_at desc), '[]')
              from (select * from v2_bonds where empire_id = eid order by issued_at desc limit 10) b),
    'hist', (select coalesce(jsonb_agg(jsonb_build_object('at', x.at, 'income', x.income, 'expense', x.expense, 'infl', x.infl, 'cur', x.cur, 'rate', x.rate) order by x.id), '[]')
             from (select * from v2_fin_hist where empire_id = eid order by id desc limit 24) x),
    'indicators', jsonb_build_object('satisfaction', round(s.satisfaction), 'stability', round(s.stability), 'prosperity', round(s.prosperity), 'army_loyalty', round(s.army_loyalty)));
end $$;

create or replace function public.v2_fin_idem(p_fn text, p_idem text, out uid uuid, out eid uuid, out cached jsonb) returns record
language plpgsql security definer set search_path = public as $$
begin
  select * into uid, eid, cached from v2_gov_idem(p_fn, p_idem);
  if cached is null then perform v2_fin_settle(eid); end if;
end $$;

create or replace function public.v2_bank_rate(p_delta numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; f v2_fin; nr numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('bank_rate', p_idem); if cached is not null then return cached; end if;
  if p_delta not in (-0.5, 0.5) then raise exception 'RATE_STEP_INVALID'; end if;
  select * into f from v2_fin where empire_id = eid for update;
  if f.rate_at is not null and now() < f.rate_at + make_interval(mins => v2_num('v2.bank_cooldown_min', 15)::int) then raise exception 'COOLDOWN'; end if;
  nr := f.rate + p_delta; if nr < 0 or nr > 15 then raise exception 'RATE_OUT_OF_RANGE'; end if;
  update v2_fin set rate = nr, rate_at = now() where empire_id = eid;
  perform v2_fin_settle(eid);
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'bank', jsonb_build_object('rate', nr));
  insert into audit_log (actor, action, detail) values (uid, 'v2.bank_rate', jsonb_build_object('empire', eid, 'rate', nr));
  out := jsonb_build_object('ok', true, 'rate', nr); insert into v2_idem values (uid, 'bank_rate', p_idem, out); return out;
end $$;

create or replace function public.v2_budget_set(p_bud jsonb, p_tax numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; k text; v numeric; nb jsonb := '{}'; out jsonb; keys text[] := array['health','edu','def','infra','sec','rsch','soc'];
begin
  select * into uid, eid, cached from v2_fin_idem('budget_set', p_idem); if cached is not null then return cached; end if;
  if p_tax is null or p_tax < 5 or p_tax > 50 then raise exception 'TAX_OUT_OF_RANGE'; end if;
  foreach k in array keys loop
    if not (p_bud ? k) then raise exception 'BUDGET_KEY_MISSING'; end if;
    v := (p_bud ->> k)::numeric; if v < 0 or v > 50 or v <> trunc(v) then raise exception 'BUDGET_VALUE_INVALID'; end if;
    nb := nb || jsonb_build_object(k, v);
  end loop;
  if (select count(*) from jsonb_object_keys(p_bud)) <> 7 then raise exception 'BUDGET_KEY_UNKNOWN'; end if;
  if v2_fin_spend_pct(nb) > v2_num('v2.budget_cap', 90) then raise exception 'BUDGET_OVER_CAP'; end if;
  perform v2_fin_settle(eid);  -- تسوية الساعات السابقة بالإعدادات القديمة قبل التبديل
  update v2_fin set bud = nb where empire_id = eid;
  update empire_state set tax_rate = p_tax / 100 where empire_id = eid;
  perform v2_fin_settle(eid);
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'budget', jsonb_build_object('tax', p_tax) || nb);
  insert into audit_log (actor, action, detail) values (uid, 'v2.budget', jsonb_build_object('empire', eid, 'tax', p_tax, 'bud', nb));
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'budget_set', p_idem, out); return out;
end $$;

create or replace function public.v2_bond_issue(p_amt numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; f v2_fin; s empire_state; cap numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('bond_issue', p_idem); if cached is not null then return cached; end if;
  select * into f from v2_fin where empire_id = eid; select * into s from empire_state where empire_id = eid;
  if p_amt is null or p_amt < 1000 or p_amt <> trunc(p_amt) then raise exception 'BOND_AMOUNT_INVALID'; end if;
  if f.arrears > 0 then raise exception 'ARREARS_OUTSTANDING'; end if;
  cap := v2_num('v2.bond_cap_per_hq', 25000) * s.hq_level - coalesce((select sum(amt) from v2_bonds where empire_id = eid and state = 'active'), 0);
  if p_amt > cap then raise exception 'BOND_CAP_EXCEEDED'; end if;
  insert into v2_bonds (empire_id, amt, rate, until) values (eid, p_amt, f.rate + 2, now() + make_interval(hours => v2_num('v2.bond_hours', 48)::int));
  update empire_resources set amount = amount + p_amt where empire_id = eid and res_code = 'gold';
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'bond', jsonb_build_object('amt', p_amt, 'rate', f.rate + 2));
  insert into audit_log (actor, action, detail) values (uid, 'v2.bond', jsonb_build_object('empire', eid, 'amt', p_amt));
  out := jsonb_build_object('ok', true, 'amt', p_amt); insert into v2_idem values (uid, 'bond_issue', p_idem, out); return out;
end $$;

create or replace function public.v2_swf_move(p_dir text, p_amt numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; f v2_fin; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('swf_move', p_idem); if cached is not null then return cached; end if;
  if p_dir not in ('in', 'out') then raise exception 'DIR_INVALID'; end if;
  if p_amt is null or p_amt < 1 or p_amt <> trunc(p_amt) then raise exception 'AMOUNT_INVALID'; end if;
  select * into f from v2_fin where empire_id = eid for update;
  if p_dir = 'in' then perform v2_gov_pay(eid, p_amt); update v2_fin set swf = swf + p_amt where empire_id = eid;
  else
    if f.swf < p_amt then raise exception 'INSUFFICIENT_SWF'; end if;
    update v2_fin set swf = swf - p_amt where empire_id = eid; update empire_resources set amount = amount + p_amt where empire_id = eid and res_code = 'gold';
  end if;
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'swf_move', p_idem, out); return out;
end $$;

do $$ declare f text; begin
  foreach f in array array['v2_fin_ensure(uuid)','v2_fin_income(uuid)','v2_fin_spend_pct(jsonb)','v2_debt_total(uuid)','v2_inv_pen(uuid)','v2_fin_settle(uuid)','v2_fin_idem(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['v2_fin_state()','v2_bank_rate(numeric,text)','v2_budget_set(jsonb,numeric,text)','v2_bond_issue(numeric,text)','v2_swf_move(text,numeric,text)','v2_gov_state()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
commit;
