-- EMPIRE X 2.0 — 0113: البورصة، الاحتياطيات الاستراتيجية، التصنيف الائتماني (تربط المالية بالإنتاج والاستقرار والسندات)
-- لا يحذف بيانات قائمة. التراجع: rollback/rollback_0113.sql
begin;

create table if not exists public.v2_stk_defs (
  id text primary key, kind text not null check (kind in ('own','foreign')), icon text not null,
  name_ar text not null, name_en text not null, base numeric not null check (base > 0), ord int not null default 0);
create table if not exists public.v2_stk_hold (
  empire_id uuid not null references public.empires(id) on delete cascade, stk text not null references public.v2_stk_defs(id),
  qty bigint not null check (qty >= 0), cost numeric not null default 0 check (cost >= 0), primary key (empire_id, stk));
create table if not exists public.v2_stk_listed (
  empire_id uuid not null references public.empires(id) on delete cascade, stk text not null references public.v2_stk_defs(id),
  at timestamptz not null default now(), primary key (empire_id, stk));
create table if not exists public.v2_rsv (
  empire_id uuid not null references public.empires(id) on delete cascade, res text not null check (res in ('food','fuel','gold')),
  amt numeric not null default 0 check (amt >= 0), primary key (empire_id, res));
create table if not exists public.v2_bourse (
  empire_id uuid primary key references public.empires(id) on delete cascade, settled_at timestamptz not null default now(), div_total numeric not null default 0);

do $$ declare t text; begin
  foreach t in array array['v2_stk_defs','v2_stk_hold','v2_stk_listed','v2_rsv','v2_bourse'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  create policy v2_stk_defs_read on public.v2_stk_defs for select to authenticated using (true);
  foreach t in array array['v2_stk_hold','v2_stk_listed','v2_rsv','v2_bourse'] loop
    execute format('create policy %I on public.%I for select to authenticated using (exists (select 1 from public.empires e where e.id = empire_id and e.user_id = auth.uid()))', t || '_own', t);
  end loop;
end $$;

insert into public.v2_stk_defs (id, kind, icon, name_ar, name_en, base, ord) values
 ('cars','own','🚗','شركة السيارات الوطنية','National Motors',124.5,1),('planes','own','✈️','شركة الطيران الوطنية','National Airlines',285,2),
 ('petro','own','🛢️','شركة الطاقة الوطنية','National Energy',312,3),('elec','own','💻','شركة الإلكترونيات الوطنية','National Electronics',185,4),
 ('food_p','own','🌾','شركة الأغذية الوطنية','National Foods',82,5),('ships','own','🚢','شركة السفن الوطنية','National Shipyards',215,6),
 ('pharma','own','💊','شركة الأدوية الوطنية','National Pharma',140,7),('defense','own','🛡️','شركة الصناعات الدفاعية','National Defense',260,8),
 ('jp','foreign','🚗','شركة السيارات الآسيوية','Asia Motors',150,11),('cn','foreign','💻','شركة الإلكترونيات الشرقية','East Electronics',95,12),
 ('de','foreign','⚙️','شركة الصناعات الأوروبية','Euro Industries',210,13),('us','foreign','🚀','شركة التقنية العابرة','Trans Tech',340,14),
 ('kr','foreign','🚢','شركة السفن الشرقية','East Shipping',120,15),('fr','foreign','✈️','شركة الطيران الأوروبية','Euro Aviation',260,16)
on conflict (id) do nothing;
insert into public.game_settings (key, value) values ('v2.stk_list_cost','2500'),('v2.stk_div_h','0.003'),('v2.stk_fee','0.01'),('v2.stk_list_fx','0.01'),('v2.rsv_step','1000')
on conflict (key) do nothing;

-- سعر سهم عند فترة 5 دقائق: تموّج حتمي + ضجيج؛ الشركات الوطنية تتبع ازدهار واستقرار دولتك
create or replace function public.v2_stk_px(p_id text, p_empire uuid, p_slot bigint) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare d v2_stk_defs; h bigint; n numeric; w numeric; fund numeric := 1; s empire_state;
begin
  select * into d from v2_stk_defs where id = p_id; if not found then return null; end if;
  h := abs(hashtextextended(p_id, 7));
  n := ((abs(hashtextextended(p_id || ':' || p_slot::text, 11)) % 2001) - 1000) / 1000.0 * 0.04;
  w := 0.12 * sin(p_slot / (20.0 + h % 15) + (h % 6));
  if d.kind = 'own' and p_empire is not null then
    select * into s from empire_state where empire_id = p_empire;
    fund := 0.85 + 0.3 * (coalesce(s.prosperity, 50) + coalesce(s.stability, 50)) / 200;
  end if;
  return round(d.base * (1 + w + n) * fund, 2);
end $$;

create or replace function public.v2_slot() returns bigint language sql stable as $$ select floor(extract(epoch from now()) / 300)::bigint $$;

create or replace function public.v2_rsv_total(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$ select coalesce(sum(amt), 0) from v2_rsv where empire_id = p_empire $$;

create or replace function public.v2_rating_score(p_empire uuid) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare g v2_gov; s empire_state; f v2_fin; inv numeric;
begin
  select * into g from v2_gov where empire_id = p_empire; select * into s from empire_state where empire_id = p_empire; select * into f from v2_fin where empire_id = p_empire;
  inv := greatest(0, least(100, 50 + coalesce(g.inv_adj, 0) + s.prosperity * 0.2 - v2_inv_pen(p_empire)));
  return round(greatest(0, least(100, .35 * inv + .2 * (100 - v2_corr(p_empire)) + .2 * s.stability + .15 * s.prosperity + 10
     - least(25, v2_debt_total(p_empire) / 4000) - greatest(0, coalesce(f.infl, 3) - 6) * 2)), 1);
end $$;

create or replace function public.v2_rating_letter(p_score numeric) returns text
language sql immutable as $$ select case when p_score >= 85 then 'AAA' when p_score >= 75 then 'AA' when p_score >= 65 then 'A' when p_score >= 55 then 'BBB'
  when p_score >= 45 then 'BB' when p_score >= 35 then 'B' when p_score >= 25 then 'CCC' else 'D' end $$;

create or replace function public.v2_rating_spread(p_empire uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select case v2_rating_letter(v2_rating_score(p_empire)) when 'AAA' then -0.5 when 'AA' then 0 when 'A' then 0.5 when 'BBB' then 1 when 'BB' then 2 when 'B' then 3 when 'CCC' then 4.5 else 6 end $$;

-- تسوية: أرباح موزعة 0.3%/س على قيمة المحفظة + أثر الاحتياطيات على الاستقرار
create or replace function public.v2_bourse_settle(p_empire uuid) returns void
language plpgsql security definer set search_path = public as $$
declare b v2_bourse; h int; val numeric; dv numeric; rv numeric;
begin
  insert into v2_bourse (empire_id) values (p_empire) on conflict do nothing;
  select * into b from v2_bourse where empire_id = p_empire for update;
  h := least(48, floor(extract(epoch from (now() - b.settled_at)) / 3600))::int;
  if h < 1 then return; end if;
  select coalesce(sum(x.qty * v2_stk_px(x.stk, p_empire, v2_slot())), 0) into val from v2_stk_hold x where x.empire_id = p_empire;
  dv := round(val * v2_num('v2.stk_div_h', 0.003) * h);
  if dv > 0 then update empire_resources set amount = amount + dv where empire_id = p_empire and res_code = 'gold'; end if;
  rv := least(5, v2_rsv_total(p_empire) / 6000);
  if rv > 0 then perform v2_ind_add(p_empire, 'stability', rv * 0.1 * h); end if;
  update v2_bourse set settled_at = b.settled_at + make_interval(hours => h), div_total = div_total + dv where empire_id = p_empire;
end $$;

create or replace function public.v2_fin_idem(p_fn text, p_idem text, out uid uuid, out eid uuid, out cached jsonb) returns record
language plpgsql security definer set search_path = public as $$
begin
  select * into uid, eid, cached from v2_gov_idem(p_fn, p_idem);
  if cached is null then perform v2_fin_settle(eid); perform v2_bourse_settle(eid); end if;
end $$;

create or replace function public.v2_bourse_state() returns jsonb
language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sl bigint := v2_slot(); sc numeric; val numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  perform 1 from empire_state where empire_id = eid for update;
  perform v2_settle_at(eid, now()); perform v2_gov_settle(eid); perform v2_fin_settle(eid); perform v2_bourse_settle(eid);
  sc := v2_rating_score(eid);
  select coalesce(sum(x.qty * v2_stk_px(x.stk, eid, sl)), 0) into val from v2_stk_hold x where x.empire_id = eid;
  return jsonb_build_object('server_time', now(), 'list_cost', v2_num('v2.stk_list_cost', 2500),
    'index', round(14000 * (select sum(v2_stk_px(id, eid, sl)) / sum(base) from v2_stk_defs where kind = 'own'), 1),
    'index_prev', round(14000 * (select sum(v2_stk_px(id, eid, sl - 12)) / sum(base) from v2_stk_defs where kind = 'own'), 1),
    'portfolio', round(val), 'div_h', round(val * v2_num('v2.stk_div_h', 0.003)), 'div_total', (select div_total from v2_bourse where empire_id = eid),
    'stocks', (select jsonb_agg(jsonb_build_object('id', d.id, 'kind', d.kind, 'icon', d.icon, 'name_ar', d.name_ar, 'name_en', d.name_en,
        'px', v2_stk_px(d.id, eid, sl), 'prev', v2_stk_px(d.id, eid, sl - 12), 'qty', coalesce(h.qty, 0), 'cost', coalesce(round(h.cost), 0),
        'listed', l.stk is not null) order by d.ord)
      from v2_stk_defs d left join v2_stk_hold h on h.stk = d.id and h.empire_id = eid left join v2_stk_listed l on l.stk = d.id and l.empire_id = eid),
    'rsv', (select jsonb_object_agg(r.res, coalesce(x.amt, 0)) from (values ('food'), ('fuel'), ('gold')) r(res) left join v2_rsv x on x.res = r.res and x.empire_id = eid),
    'rsv_bonus', round(least(5, v2_rsv_total(eid) / 6000), 1), 'rsv_step', v2_num('v2.rsv_step', 1000),
    'rating', jsonb_build_object('score', sc, 'letter', v2_rating_letter(sc), 'spread', v2_rating_spread(eid)),
    'avail', (select jsonb_object_agg(res_code, floor(amount)) from empire_resources where empire_id = eid and res_code in ('food', 'fuel', 'gold')));
end $$;

create or replace function public.v2_stk_buy(p_stk text, p_qty bigint, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; px numeric; v_cost numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('stk_buy', p_idem); if cached is not null then return cached; end if;
  if not exists (select 1 from v2_stk_defs where id = p_stk) then raise exception 'STOCK_UNKNOWN'; end if;
  if p_qty is null or p_qty < 1 or p_qty > 100000 then raise exception 'QTY_INVALID'; end if;
  px := v2_stk_px(p_stk, eid, v2_slot()); v_cost := ceil(px * p_qty * (1 + v2_num('v2.stk_fee', 0.01)));
  perform v2_gov_pay(eid, v_cost);
  insert into v2_stk_hold (empire_id, stk, qty, cost) values (eid, p_stk, p_qty, v_cost)
    on conflict (empire_id, stk) do update set qty = v2_stk_hold.qty + p_qty, cost = v2_stk_hold.cost + v_cost;
  insert into audit_log (actor, action, detail) values (uid, 'v2.stk_buy', jsonb_build_object('empire', eid, 'stk', p_stk, 'qty', p_qty, 'cost', v_cost));
  out := jsonb_build_object('ok', true, 'cost', v_cost, 'px', px); insert into v2_idem values (uid, 'stk_buy', p_idem, out); return out;
end $$;

create or replace function public.v2_stk_sell(p_stk text, p_qty bigint, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; px numeric; gain numeric; hd v2_stk_hold; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('stk_sell', p_idem); if cached is not null then return cached; end if;
  if p_qty is null or p_qty < 1 then raise exception 'QTY_INVALID'; end if;
  select * into hd from v2_stk_hold where empire_id = eid and stk = p_stk for update;
  if not found or hd.qty < p_qty then raise exception 'INSUFFICIENT_SHARES'; end if;
  px := v2_stk_px(p_stk, eid, v2_slot()); gain := floor(px * p_qty * (1 - v2_num('v2.stk_fee', 0.01)));
  update v2_stk_hold set qty = qty - p_qty, cost = cost * (qty - p_qty)::numeric / qty where empire_id = eid and stk = p_stk;
  update empire_resources set amount = amount + gain where empire_id = eid and res_code = 'gold';
  insert into audit_log (actor, action, detail) values (uid, 'v2.stk_sell', jsonb_build_object('empire', eid, 'stk', p_stk, 'qty', p_qty, 'gain', gain));
  out := jsonb_build_object('ok', true, 'gain', gain, 'px', px); insert into v2_idem values (uid, 'stk_sell', p_idem, out); return out;
end $$;

-- تأسيس/إدراج شركة وطنية: يرفع الإنتاج +1% (حد أقصى 8 شركات) ويُحتسب في تصنيف البورصة
create or replace function public.v2_stk_list(p_stk text, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('stk_list', p_idem); if cached is not null then return cached; end if;
  if not exists (select 1 from v2_stk_defs where id = p_stk and kind = 'own') then raise exception 'STOCK_UNKNOWN'; end if;
  if exists (select 1 from v2_stk_listed where empire_id = eid and stk = p_stk) then raise exception 'ALREADY_LISTED'; end if;
  perform v2_gov_pay(eid, v2_num('v2.stk_list_cost', 2500));
  insert into v2_stk_listed (empire_id, stk) values (eid, p_stk);
  insert into v2_effect_instances (empire_id, target, value, source, expires_at) values (eid, 'mod.prod_mult', v2_num('v2.stk_list_fx', 0.01), 'bourse:' || p_stk, now() + interval '3650 days');
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'bourse', jsonb_build_object('listed', p_stk));
  insert into audit_log (actor, action, detail) values (uid, 'v2.stk_list', jsonb_build_object('empire', eid, 'stk', p_stk));
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'stk_list', p_idem, out); return out;
end $$;

create or replace function public.v2_rsv_move(p_res text, p_dir text, p_amt numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; st numeric := v2_num('v2.rsv_step', 1000); have numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('rsv_move', p_idem); if cached is not null then return cached; end if;
  if p_res not in ('food', 'fuel', 'gold') then raise exception 'RES_INVALID'; end if;
  if p_dir not in ('in', 'out') then raise exception 'DIR_INVALID'; end if;
  if p_amt is null or p_amt < st or p_amt <> trunc(p_amt) or p_amt > st * 100 then raise exception 'AMOUNT_INVALID'; end if;
  insert into v2_rsv (empire_id, res) values (eid, p_res) on conflict do nothing;
  if p_dir = 'in' then
    select amount into have from empire_resources where empire_id = eid and res_code = p_res for update;
    if have < p_amt then raise exception 'INSUFFICIENT_RESOURCE'; end if;
    update empire_resources set amount = amount - p_amt where empire_id = eid and res_code = p_res;
    update v2_rsv set amt = amt + p_amt where empire_id = eid and res = p_res;
  else
    select amt into have from v2_rsv where empire_id = eid and res = p_res for update;
    if have < p_amt then raise exception 'INSUFFICIENT_RESERVE'; end if;
    update v2_rsv set amt = amt - p_amt where empire_id = eid and res = p_res;
    update empire_resources set amount = amount + p_amt where empire_id = eid and res_code = p_res;
  end if;
  out := jsonb_build_object('ok', true); insert into v2_idem values (uid, 'rsv_move', p_idem, out); return out;
end $$;

-- ربط: فائدة السندات تتأثر بالتصنيف الائتماني
create or replace function public.v2_bond_issue(p_amt numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; f v2_fin; s empire_state; cap numeric; br numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_fin_idem('bond_issue', p_idem); if cached is not null then return cached; end if;
  select * into f from v2_fin where empire_id = eid; select * into s from empire_state where empire_id = eid;
  if p_amt is null or p_amt < 1000 or p_amt <> trunc(p_amt) then raise exception 'BOND_AMOUNT_INVALID'; end if;
  if f.arrears > 0 then raise exception 'ARREARS_OUTSTANDING'; end if;
  cap := v2_num('v2.bond_cap_per_hq', 25000) * s.hq_level - coalesce((select sum(amt) from v2_bonds where empire_id = eid and state = 'active'), 0);
  if p_amt > cap then raise exception 'BOND_CAP_EXCEEDED'; end if;
  br := greatest(0, f.rate + 2 + v2_rating_spread(eid));
  insert into v2_bonds (empire_id, amt, rate, until) values (eid, p_amt, br, now() + make_interval(hours => v2_num('v2.bond_hours', 48)::int));
  update empire_resources set amount = amount + p_amt where empire_id = eid and res_code = 'gold';
  insert into v2_gov_log (empire_id, kind, detail) values (eid, 'bond', jsonb_build_object('amt', p_amt, 'rate', br));
  insert into audit_log (actor, action, detail) values (uid, 'v2.bond', jsonb_build_object('empire', eid, 'amt', p_amt));
  out := jsonb_build_object('ok', true, 'amt', p_amt, 'rate', br); insert into v2_idem values (uid, 'bond_issue', p_idem, out); return out;
end $$;

do $$ declare f text; begin
  foreach f in array array['v2_stk_px(text,uuid,bigint)','v2_slot()','v2_rsv_total(uuid)','v2_rating_score(uuid)','v2_rating_letter(numeric)','v2_rating_spread(uuid)','v2_bourse_settle(uuid)','v2_fin_idem(text,text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['v2_bourse_state()','v2_stk_buy(text,bigint,text)','v2_stk_sell(text,bigint,text)','v2_stk_list(text,text)','v2_rsv_move(text,text,numeric,text)','v2_bond_issue(numeric,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
commit;
