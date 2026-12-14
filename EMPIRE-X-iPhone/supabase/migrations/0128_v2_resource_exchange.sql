-- 0128: سوق تبادل الموارد — ذهب/حديد → خشب/حجر (اتجاه واحد فقط: لا تبادل دائري)، سعر متغيّر مرتبط بحجم الطلب اليومي على السيرفر،
-- حد يومي لكل دولة = 30,000 × مستوى السوق (بمكافئ ذهب)، منع تكرار العملية (idempotency)، سجل كامل، إظهار التكلفة قبل التأكيد (quote).
begin;
insert into public.game_settings (key,value) values
 ('v2.exch_base_price','3'),('v2.exch_max_price','9'),('v2.exch_daily_per_market','30000'),('v2.exch_iron_ratio','0.5'),
 ('v2.exch_ref_per_empire','25000'),('v2.exch_min_ref','200000'),('v2.exch_min_out','100'),('v2.exch_max_out','100000')
on conflict (key) do nothing;
create table if not exists public.v2_exchange_day (server_id uuid not null, day date not null, vol numeric not null default 0, primary key (server_id, day));
create table if not exists public.v2_exchange_log (
  id bigserial primary key, empire_id uuid not null references public.empires(id) on delete cascade, at timestamptz not null default now(),
  from_res text not null, to_res text not null, amount_out numeric not null, cost numeric not null, price numeric not null, gold_equiv numeric not null);
create index if not exists v2_exchange_log_emp on public.v2_exchange_log (empire_id, at desc);
alter table public.v2_exchange_day enable row level security; alter table public.v2_exchange_log enable row level security;
drop policy if exists exch_log_own on public.v2_exchange_log;
create policy exch_log_own on public.v2_exchange_log for select to authenticated using (empire_id = public.v2_my_empire());
revoke all on public.v2_exchange_day, public.v2_exchange_log from anon, authenticated; grant select on public.v2_exchange_log to authenticated;

-- السعر الحالي (ذهب لكل وحدة هدف): قاعدة + (أقصى − قاعدة) × min(1, حجم اليوم / مرجع الطلب)
create or replace function public.v2_exch_price(p_server uuid) returns numeric language plpgsql stable security definer set search_path = public as $$
declare dv numeric; n int; ref numeric;
begin
  select coalesce(d.vol, 0) into dv from v2_exchange_day d where d.server_id = p_server and d.day = current_date; -- v2_exchange_day where server_id = p_server and day = current_date;
  select count(*) into n from empires where server_id = p_server;
  ref := greatest(v2_num('v2.exch_min_ref', 200000), n * v2_num('v2.exch_ref_per_empire', 25000));
  return round(v2_num('v2.exch_base_price', 3) + (v2_num('v2.exch_max_price', 9) - v2_num('v2.exch_base_price', 3)) * least(1, coalesce(dv, 0) / ref), 4);
end $$;

create or replace function public.v2_exchange_quote(p_from text, p_to text, p_out numeric) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); sv uuid; price numeric; cost numeric; ml int; used numeric; lim numeric; ge numeric;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_from not in ('gold','iron') or p_to not in ('wood','stone') then raise exception 'RES_INVALID'; end if;
  if p_out is null or p_out <> trunc(p_out) or p_out < v2_num('v2.exch_min_out', 100) or p_out > v2_num('v2.exch_max_out', 100000) then raise exception 'AMOUNT_INVALID'; end if;
  select server_id into sv from empires where id = eid; price := v2_exch_price(sv);
  cost := ceil(p_out * price * case when p_from = 'iron' then v2_num('v2.exch_iron_ratio', 0.5) else 1 end);
  ge := case when p_from = 'iron' then cost / v2_num('v2.exch_iron_ratio', 0.5) else cost end;
  select coalesce(level, 0) into ml from buildings where empire_id = eid and code = 'market';
  lim := v2_num('v2.exch_daily_per_market', 30000) * coalesce(ml, 0);
  select coalesce(sum(gold_equiv), 0) into used from v2_exchange_log where empire_id = eid and at >= date_trunc('day', now());
  return jsonb_build_object('from', p_from, 'to', p_to, 'out', p_out, 'price', price, 'cost', cost, 'gold_equiv', ge, 'market_level', coalesce(ml, 0),
    'daily_limit', lim, 'used_today', used, 'remaining', greatest(0, lim - used), 'ok', coalesce(ml, 0) >= 1 and ge <= greatest(0, lim - used));
end $$;

create or replace function public.v2_exchange(p_from text, p_to text, p_out numeric, p_max_cost numeric, p_idem text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid; eid uuid; cached jsonb; q jsonb; sv uuid; cost numeric; have numeric; cur numeric; capv numeric; out jsonb;
begin
  select * into uid, eid, cached from v2_gov_idem('exchange', p_idem); if cached is not null then return cached; end if;
  q := v2_exchange_quote(p_from, p_to, p_out);
  if (q->>'market_level')::int < 1 then raise exception 'MARKET_REQUIRED'; end if;
  if (q->>'gold_equiv')::numeric > (q->>'remaining')::numeric then raise exception 'DAILY_LIMIT'; end if;
  cost := (q->>'cost')::numeric;
  if p_max_cost is null or cost > p_max_cost then raise exception 'PRICE_CHANGED'; end if;
  select amount into have from empire_resources where empire_id = eid and res_code = p_from for update;
  if have is null or have < cost then raise exception 'INSUFFICIENT_%', upper(p_from); end if;
  select amount into cur from empire_resources where empire_id = eid and res_code = p_to for update; capv := v2_cap(eid, p_to);
  if capv is not null and cur + p_out > capv then raise exception 'STORAGE_FULL'; end if;
  update empire_resources set amount = amount - cost where empire_id = eid and res_code = p_from;
  update empire_resources set amount = amount + p_out where empire_id = eid and res_code = p_to;
  select server_id into sv from empires where id = eid;
  insert into v2_exchange_day (server_id, day, vol) values (sv, current_date, (q->>'gold_equiv')::numeric) on conflict (server_id, day) do update set vol = v2_exchange_day.vol + excluded.vol;
  insert into v2_exchange_log (empire_id, from_res, to_res, amount_out, cost, price, gold_equiv) values (eid, p_from, p_to, p_out, cost, (q->>'price')::numeric, (q->>'gold_equiv')::numeric);
  insert into audit_log (actor, action, detail) values (uid, 'v2.exchange', jsonb_build_object('empire', eid, 'from', p_from, 'to', p_to, 'out', p_out, 'cost', cost));
  out := jsonb_build_object('ok', true, 'price', q->'price', 'cost', cost, 'out', p_out);
  insert into v2_idem values (uid, 'exchange', p_idem, out); return out;
end $$;
revoke all on function public.v2_exch_price(uuid) from public, anon, authenticated;
revoke all on function public.v2_exchange_quote(text,text,numeric) from public, anon;
revoke all on function public.v2_exchange(text,text,numeric,numeric,text) from public, anon;
grant execute on function public.v2_exchange_quote(text,text,numeric) to authenticated;
grant execute on function public.v2_exchange(text,text,numeric,numeric,text) to authenticated;
commit;
