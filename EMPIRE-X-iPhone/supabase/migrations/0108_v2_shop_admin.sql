-- 0108: متجر v2 (Sandbox/Mock فقط — لا دفع حقيقي) + VIP + حدود شراء + أدوات إدارة وتحليلات (تعيد استخدام RBAC/Audit القديم 0010).
-- الأسعار تجريبية وغير معتمدة تجاريًا.
begin;
update public.game_settings set value = '30'::jsonb where key = 'v2.season_days' and value = '90'::jsonb;
insert into public.game_settings (key,value) values ('v2.season_days','30'),('v2.sandbox_payments','1'),('v2.real_payments','0'),('v2.spend_cap_sar_daily','200'),('v2.vip_prod_bonus','0.05'),('v2.royal_prod_bonus','0.10'),('v2.royal_tax_bonus','0.10') on conflict (key) do nothing;
create table if not exists public.v2_shop_defs (code text primary key, kind text not null check (kind in ('gems','speedup','vip','royal','cosmetic')), name_ar text not null, name_en text not null,
  price_sar numeric not null check (price_sar >= 0), grants jsonb not null, daily_limit int not null default 5, enabled boolean not null default true, sort int not null default 0);
create table if not exists public.v2_purchases (id bigserial primary key, empire_id uuid not null references public.empires(id), user_id uuid not null, product text not null references public.v2_shop_defs(code),
  provider text not null default 'sandbox' check (provider = 'sandbox'), status text not null default 'pending' check (status in ('pending','paid','refunded','failed')), amount_sar numeric not null,
  receipt text not null unique, idem text not null, created_at timestamptz not null default now(), paid_at timestamptz, refunded_at timestamptz, refund_reason text, unique (user_id, idem));
create table if not exists public.v2_subs (empire_id uuid references public.empires(id) on delete cascade, kind text check (kind in ('vip','royal')), ends_at timestamptz not null, primary key (empire_id, kind));
alter table public.v2_shop_defs enable row level security; alter table public.v2_purchases enable row level security; alter table public.v2_subs enable row level security;
create policy v2_shop_read on public.v2_shop_defs for select to authenticated using (enabled);
create policy v2_pur_own on public.v2_purchases for select to authenticated using (user_id = auth.uid());
create policy v2_subs_own on public.v2_subs for select to authenticated using (empire_id = v2_my_empire());
grant select on public.v2_shop_defs, public.v2_purchases, public.v2_subs to authenticated;
revoke insert, update, delete on public.v2_shop_defs, public.v2_purchases, public.v2_subs from anon, authenticated;
insert into public.v2_shop_defs (code, kind, name_ar, name_en, price_sar, grants, daily_limit, sort) values
 ('gems_s','gems','حزمة جواهر صغيرة','Small gem pack',4.99,'{"gems":100}',5,1),
 ('gems_m','gems','حزمة جواهر متوسطة','Medium gem pack',19.99,'{"gems":450}',5,2),
 ('gems_l','gems','حزمة جواهر كبيرة','Large gem pack',49.99,'{"gems":1200}',3,3),
 ('speed_s','speedup','تسريع 60 دقيقة','Speedup 60m',2.99,'{"speedup_min":60}',5,4),
 ('vip_30','vip','VIP شهر','VIP 30 days',14.99,'{"vip_days":30}',1,5),
 ('royal_30','royal','اشتراك ملكي شهر','Royal 30 days',29.99,'{"royal_days":30}',1,6) on conflict do nothing;

create or replace function public.v2_shop_list() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  return jsonb_build_object('sandbox', v2_num('v2.sandbox_payments',1) = 1, 'real', false, 'note', 'Sandbox/Mock — أسعار تجريبية غير نهائية',
   'products', coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object('left_today', greatest(0, d.daily_limit - (select count(*) from v2_purchases p where p.empire_id = eid and p.product = d.code and p.status = 'paid' and p.created_at > now() - interval '24 hours'))) order by d.sort) from v2_shop_defs d where d.enabled), '[]'),
   'subs', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'ends_at', ends_at)) from v2_subs where empire_id = eid and ends_at > now()), '[]')); end $$;

create or replace function public.v2_purchase_start(p_product text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); d v2_shop_defs; r v2_purchases; spent numeric; used int; begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 then raise exception 'PAYMENTS_DISABLED'; end if;
  select * into r from v2_purchases where user_id = uid and idem = p_idem; if found then return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end if;
  select * into d from v2_shop_defs where code = p_product and enabled; if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  select count(*) into used from v2_purchases where empire_id = eid and product = p_product and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if used >= d.daily_limit then raise exception 'DAILY_LIMIT'; end if;
  select coalesce(sum(amount_sar),0) into spent from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if spent + d.price_sar > v2_num('v2.spend_cap_sar_daily', 200) then raise exception 'SPEND_CAP'; end if;
  insert into v2_purchases (empire_id, user_id, product, amount_sar, receipt, idem) values (eid, uid, p_product, d.price_sar, md5(random()::text || clock_timestamp()::text || uid::text), p_idem) returning * into r;
  return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end $$;

-- تأكيد Sandbox: يتحقق من الإيصال الصادر من الخادم، مرة واحدة، خلال 30 دقيقة. (مزود حقيقي لاحقًا يستبدل هذه الدالة بتحقق إيصال المتجر)
create or replace function public.v2_purchase_confirm(p_id bigint, p_receipt text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; days int; kd text; base timestamptz; begin
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt <> p_receipt or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  for k, v in select key, value::numeric from jsonb_each_text(d.grants) loop
    if k in ('vip_days','royal_days') then
      kd := case k when 'vip_days' then 'vip' else 'royal' end; days := v::int; base := greatest(now(), coalesce((select ends_at from v2_subs where empire_id = r.empire_id and kind = kd), now()));
      insert into v2_subs (empire_id, kind, ends_at) values (r.empire_id, kd, base + make_interval(days => days)) on conflict (empire_id, kind) do update set ends_at = excluded.ends_at;
      if kd = 'vip' then insert into v2_effect_instances (empire_id, target, value, expires_at) values (r.empire_id, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), base + make_interval(days => days)); end if;
      if kd = 'royal' then insert into v2_effect_instances (empire_id, target, value, expires_at) values (r.empire_id, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), base + make_interval(days => days)), (r.empire_id, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), base + make_interval(days => days)); end if;
    else update empire_resources set amount = amount + v where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_gems_speedup(p_gems int) returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); g numeric; begin
  if eid is null then raise exception 'NO_EMPIRE'; end if; if p_gems < 1 or p_gems > 500 then raise exception 'COUNT_INVALID'; end if;
  select amount into g from empire_resources where empire_id = eid and res_code = 'gems' for update; if g < p_gems then raise exception 'INSUFFICIENT_RESOURCES'; end if;
  update empire_resources set amount = amount - p_gems where empire_id = eid and res_code = 'gems';
  update empire_resources set amount = amount + p_gems * 6 where empire_id = eid and res_code = 'speedup_min'; return jsonb_build_object('ok', true, 'minutes', p_gems * 6); end $$;

-- ===== الإدارة (تعيد استخدام _admin_require/_admin_audit/_admin_reason من 0010)
create or replace function public.v2_admin_setting_set(p_key text, p_value numeric, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; old jsonb; lo numeric; hi numeric; begin
  m := _admin_require('economy.settings'); perform _admin_reason(p_reason);
  if p_key not in ('v2.season_days','v2.protection_max_days','v2.protection_hard_days','v2.attack_cooldown_min','v2.loot_pct','v2.aid_daily_pct','v2.trade_daily_max','v2.spend_cap_sar_daily','v2.vip_prod_bonus','v2.royal_prod_bonus','v2.royal_tax_bonus','v2.terrain_bonus','v2.terrain_match_bonus','v2.style_econ_tax','v2.style_ind_prod','v2.style_mil_iron') then raise exception 'KEY_NOT_ALLOWED'; end if;
  lo := 0; hi := case when p_key in ('v2.season_days','v2.protection_max_days','v2.protection_hard_days') then 365 when p_key = 'v2.spend_cap_sar_daily' then 5000 when p_key in ('v2.attack_cooldown_min','v2.trade_daily_max') then 1440 else 0.5 end;
  if p_key = 'v2.season_days' then lo := 7; end if;
  if p_value < lo or p_value > hi then raise exception 'VALUE_OUT_OF_RANGE'; end if;
  select value into old from game_settings where key = p_key;
  insert into game_settings (key, value) values (p_key, to_jsonb(p_value)) on conflict (key) do update set value = excluded.value;
  perform _admin_audit('v2.setting.set', 'setting', p_key, to_jsonb(old), to_jsonb(p_value), p_reason); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_admin_event_save(p_id bigint, p_title_ar text, p_title_en text, p_desc_ar text, p_desc_en text, p_starts timestamptz, p_ends timestamptz, p_target text, p_value numeric, p_server uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; id bigint; begin
  m := _admin_require(case when p_id is null then 'events.create' else 'events.edit' end); perform _admin_reason(p_reason);
  if p_id is null then insert into v2_events (server_id,title_ar,title_en,desc_ar,desc_en,starts_at,ends_at,mod_target,mod_value) values (p_server,p_title_ar,p_title_en,p_desc_ar,p_desc_en,p_starts,p_ends,p_target,p_value) returning v2_events.id into id;
  else update v2_events set title_ar=p_title_ar,title_en=p_title_en,desc_ar=p_desc_ar,desc_en=p_desc_en,starts_at=p_starts,ends_at=p_ends,mod_target=p_target,mod_value=p_value,server_id=p_server where v2_events.id=p_id and state='draft'; if not found then raise exception 'EVENT_LOCKED'; end if; id := p_id; end if;
  perform _admin_audit('v2.event.save','event',id::text,null,jsonb_build_object('title',p_title_ar),p_reason); return jsonb_build_object('id', id); end $$;

create or replace function public.v2_admin_event_state(p_id bigint, p_state text, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; begin
  if p_state not in ('published','archived') then raise exception 'STATE_INVALID'; end if;
  m := _admin_require(case when p_state = 'published' then 'events.publish' else 'events.stop' end); perform _admin_reason(p_reason);
  update v2_events set state = p_state where id = p_id; if not found then raise exception 'EVENT_NOT_FOUND'; end if;
  perform _admin_audit('v2.event.'||p_state,'event',p_id::text,null,to_jsonb(p_state),p_reason); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_admin_shop_set(p_code text, p_price numeric, p_enabled boolean, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; old v2_shop_defs; begin
  m := _admin_require('store.edit'); perform _admin_reason(p_reason); if p_price < 0 or p_price > 1000 then raise exception 'VALUE_OUT_OF_RANGE'; end if;
  select * into old from v2_shop_defs where code = p_code; if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  update v2_shop_defs set price_sar = p_price, enabled = p_enabled where code = p_code;
  perform _admin_audit('v2.shop.set','product',p_code,jsonb_build_object('price',old.price_sar,'enabled',old.enabled),jsonb_build_object('price',p_price,'enabled',p_enabled),p_reason); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_admin_refund(p_id bigint, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; r v2_purchases; d v2_shop_defs; k text; v numeric; bal numeric; begin
  m := _admin_require('store.edit'); perform _admin_reason(p_reason);
  select * into r from v2_purchases where id = p_id and status = 'paid' for update; if not found then raise exception 'PURCHASE_NOT_REFUNDABLE'; end if;
  select * into d from v2_shop_defs where code = r.product;
  for k, v in select key, value::numeric from jsonb_each_text(d.grants) loop
    if k in ('vip_days','royal_days') then update v2_subs set ends_at = greatest(now(), ends_at - make_interval(days => v::int)) where empire_id = r.empire_id and kind = case k when 'vip_days' then 'vip' else 'royal' end;
    else select amount into bal from empire_resources where empire_id = r.empire_id and res_code = k; update empire_resources set amount = greatest(0, amount - v) where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'refunded', refunded_at = now(), refund_reason = p_reason where id = r.id;
  perform _admin_audit('v2.purchase.refund','purchase',p_id::text,jsonb_build_object('status','paid'),jsonb_build_object('status','refunded'),p_reason); return jsonb_build_object('ok', true); end $$;

create or replace function public.v2_admin_analytics() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; tot int; r jsonb; begin
  m := _admin_require('analytics.view'); select count(*) into tot from empires;
  r := jsonb_build_object('empires', tot, 'dau', (select count(*) from empire_state where last_seen_at > now() - interval '24 hours'), 'wau', (select count(*) from empire_state where last_seen_at > now() - interval '7 days'), 'mau', (select count(*) from empire_state where last_seen_at > now() - interval '30 days'),
   'retention_note', 'تقريبي: عودة اللاعب بعد n يوم من التأسيس (آخر ظهور ≥ تأسيس+n)',
   'd1', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '1 day' and s.last_seen_at >= e.created_at + interval '1 day'), 'd1_base', (select count(*) from empires where created_at < now() - interval '1 day'),
   'd7', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '7 days' and s.last_seen_at >= e.created_at + interval '7 days'), 'd7_base', (select count(*) from empires where created_at < now() - interval '7 days'),
   'd30', (select count(*) from empires e join empire_state s on s.empire_id = e.id where e.created_at < now() - interval '30 days' and s.last_seen_at >= e.created_at + interval '30 days'), 'd30_base', (select count(*) from empires where created_at < now() - interval '30 days'),
   'revenue_sandbox_sar', (select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid'), 'paying', (select count(distinct user_id) from v2_purchases where status = 'paid'),
   'arpu_sandbox', case when tot = 0 then 0 else round((select coalesce(sum(amount_sar),0) from v2_purchases where status = 'paid') / tot, 2) end,
   'battles_24h', (select count(*) from v2_battles where at > now() - interval '24 hours'), 'trades_24h', (select count(*) from v2_trade_offers where status = 'sold' and closed_at > now() - interval '24 hours'),
   'alliances', (select count(*) from v2_alliances), 'protected', (select count(*) from empire_state where protection_state in ('active','expiring')), 'ftue_done', (select count(*) from empire_state where ftue_completed_at is not null));
  return r; end $$;

create or replace function public.v2_admin_players(p_q text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; begin m := _admin_require('players.view');
  return coalesce((select jsonb_agg(x) from (select jsonb_build_object('id', e.id, 'name', e.name, 'server', e.server_id, 'style', e.ruler_style, 'hq', s.hq_level, 'power', s.power, 'protection', s.protection_state, 'created', e.created_at, 'last_seen', s.last_seen_at) x
    from empires e join empire_state s on s.empire_id = e.id where p_q is null or e.name ilike '%' || p_q || '%' order by s.power desc limit 50) q), '[]'); end $$;

create or replace function public.v2_admin_servers() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; begin m := _admin_require('servers.view');
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'created', s.created_at, 'day', floor(extract(epoch from (now() - s.created_at)) / 86400), 'empires', (select count(*) from empires e where e.server_id = s.id), 'max', s.max_players, 'status', s.status) order by s.created_at) from servers s), '[]'); end $$;

revoke all on function public.v2_shop_list(), public.v2_purchase_start(text,text), public.v2_purchase_confirm(bigint,text), public.v2_gems_speedup(int), public.v2_admin_setting_set(text,numeric,text),
  public.v2_admin_event_save(bigint,text,text,text,text,timestamptz,timestamptz,text,numeric,uuid,text), public.v2_admin_event_state(bigint,text,text), public.v2_admin_shop_set(text,numeric,boolean,text), public.v2_admin_refund(bigint,text),
  public.v2_admin_analytics(), public.v2_admin_players(text), public.v2_admin_servers() from public, anon;
grant execute on function public.v2_shop_list(), public.v2_purchase_start(text,text), public.v2_purchase_confirm(bigint,text), public.v2_gems_speedup(int), public.v2_admin_setting_set(text,numeric,text),
  public.v2_admin_event_save(bigint,text,text,text,text,timestamptz,timestamptz,text,numeric,uuid,text), public.v2_admin_event_state(bigint,text,text), public.v2_admin_shop_set(text,numeric,boolean,text), public.v2_admin_refund(bigint,text),
  public.v2_admin_analytics(), public.v2_admin_players(text), public.v2_admin_servers() to authenticated;
commit;
