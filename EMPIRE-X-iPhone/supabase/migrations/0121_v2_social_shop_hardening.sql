-- EMPIRE X 2.0 — 0121: جسر الأصدقاء/المحادثات (server_players) + تحصين جوائز المواسم + تحصين المتجر/الاشتراكات + حدود إعدادات الإدارة.
-- لا حذف بيانات. التراجع: rollback/rollback_0121.sql
begin;
-- ===== جسر اجتماعي: كل إمبراطورية v2 تظهر كلاعب خادم للأصدقاء والمحادثات =====
create or replace function public.v2_sp_bridge() returns trigger language plpgsql security definer set search_path = public as $$
begin
 insert into server_players (server_id, user_id, country_id) values (new.server_id, new.user_id, 'v2_' || replace(new.id::text, '-', ''))
 on conflict do nothing;
 return new;
end $$;
revoke all on function public.v2_sp_bridge() from public, anon, authenticated;
drop trigger if exists v2_sp_bridge_t on public.empires;
create trigger v2_sp_bridge_t after insert on public.empires for each row execute function public.v2_sp_bridge();
insert into server_players (server_id, user_id, country_id)
 select e.server_id, e.user_id, 'v2_' || replace(e.id::text, '-', '') from empires e where exists (select 1 from profiles p where p.id = e.user_id)
 and not exists (select 1 from server_players s where s.server_id = e.server_id and s.user_id = e.user_id) on conflict do nothing;

-- ===== المواسم: حد أدنى للمشاركين + إغلاق موسم دون جوائز لا يُعاد فتحه =====
create table if not exists public.v2_season_closed (server_id uuid not null, season int not null, awarded boolean not null, at timestamptz not null default now(), primary key (server_id, season));
alter table public.v2_season_closed enable row level security; revoke all on public.v2_season_closed from anon, authenticated; grant select on public.v2_season_closed to authenticated;
create policy v2_sc_r on public.v2_season_closed for select to authenticated using (true);
insert into public.v2_season_closed (server_id, season, awarded) select distinct server_id, season, true from public.v2_season_awards on conflict do nothing;
insert into public.game_settings (key, value) values ('v2.season_min_empires','5'),('v2.spend_cap_sar_monthly','1000'),('v2.sub_max_days','365') on conflict (key) do nothing;
create or replace function public.v2_season_close(p_server uuid) returns int language plpgsql security definer set search_path = public as $$
declare created timestamptz; sd int := v2_num('v2.season_days', 90)::int; cur int; s int; c text; r record; n int := 0; rw numeric; endt timestamptz; cnt int;
begin
 perform pg_advisory_xact_lock(hashtext('season' || p_server::text));
 select created_at into created from servers where id = p_server; if created is null then return 0; end if;
 cur := floor(extract(epoch from (now() - created)) / 86400)::int / sd + 1;
 for s in 1..(cur - 1) loop
  if exists (select 1 from v2_season_closed where server_id = p_server and season = s) then continue; end if;
  endt := created + make_interval(days => s * sd);
  select count(*) into cnt from empires where server_id = p_server and created_at < endt;
  if cnt < v2_num('v2.season_min_empires', 5) then insert into v2_season_closed values (p_server, s, false); continue; end if;
  foreach c in array array['mil','eco','pol','ind','tech'] loop
   for r in select e.id, row_number() over (order by v2_rank_score(e.id, c) desc, e.created_at) rk from empires e where e.server_id = p_server and e.created_at < endt order by 2 limit 3 loop
    rw := v2_num('v2.season_award_' || r.rk, 5000);
    insert into v2_season_awards (server_id, season, cat, rank, empire_id, reward) values (p_server, s, c, r.rk, r.id, rw) on conflict do nothing;
    perform v2_ind_gold(r.id, rw); perform v2_rep_add(r.id, case r.rk when 1 then 2 when 2 then 1 else 0.5 end);
    perform v2_notify(r.id, 'reward', '🏅 وسام الموسم ' || s, 'المركز ' || r.rk || ' في تصنيف ' || c || ' (+' || rw || ' ذهب). تقدمك محفوظ بالكامل.', 'season:' || s); n := n + 1;
   end loop;
  end loop;
  insert into v2_season_closed values (p_server, s, true);
 end loop;
 return n;
end $$;
revoke all on function public.v2_season_close(uuid) from public, anon, authenticated;

-- ===== المتجر: سقف شهري، اشتراك بلا تراكم مزدوج للمزايا، سقف مدة، سجل مشتريات =====
create or replace function public.v2_purchase_start(p_product text, p_idem text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); d v2_shop_defs; r v2_purchases; spent numeric; used int; begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 then raise exception 'PAYMENTS_DISABLED'; end if;
  select * into r from v2_purchases where user_id = uid and idem = p_idem; if found then return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end if;
  select * into d from v2_shop_defs where code = p_product and enabled; if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  perform pg_advisory_xact_lock(hashtext('buy' || uid::text));
  select count(*) into used from v2_purchases where empire_id = eid and product = p_product and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if used >= d.daily_limit then raise exception 'DAILY_LIMIT'; end if;
  select coalesce(sum(amount_sar),0) into spent from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if spent + d.price_sar > v2_num('v2.spend_cap_sar_daily', 200) then raise exception 'SPEND_CAP'; end if;
  select coalesce(sum(amount_sar),0) into spent from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '30 days';
  if spent + d.price_sar > v2_num('v2.spend_cap_sar_monthly', 1000) then raise exception 'SPEND_CAP'; end if;
  insert into v2_purchases (empire_id, user_id, product, amount_sar, receipt, idem) values (eid, uid, p_product, d.price_sar, md5(random()::text || clock_timestamp()::text || uid::text), p_idem) returning * into r;
  return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end $$;
create or replace function public.v2_purchase_confirm(p_id bigint, p_receipt text) returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt <> p_receipt or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  for k, v in select key, value::numeric from jsonb_each_text(d.grants) loop
    if k in ('vip_days','royal_days') then
      kd := case k when 'vip_days' then 'vip' else 'royal' end; base := greatest(now(), coalesce((select ends_at from v2_subs where empire_id = r.empire_id and kind = kd), now()));
      fin := least(base + make_interval(days => v::int), now() + make_interval(days => mx));
      insert into v2_subs (empire_id, kind, ends_at) values (r.empire_id, kd, fin) on conflict (empire_id, kind) do update set ends_at = excluded.ends_at;
      if kd = 'vip' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), 'sub:vip', fin); end if;
      if kd = 'royal' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), 'sub:royal_p', fin); perform v2_fx_put(r.empire_id, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), 'sub:royal_t', fin); end if;
    else update empire_resources set amount = amount + v where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $$;
create or replace function public.v2_purchase_history() returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire();
begin if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
 return jsonb_build_object('items', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'product', p.product, 'amount', p.amount_sar, 'status', p.status, 'at', p.created_at) order by p.id desc) from (select * from v2_purchases where user_id = uid order by id desc limit 30) p), '[]'),
  'spent_day', (select coalesce(sum(amount_sar),0) from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '24 hours'),
  'spent_month', (select coalesce(sum(amount_sar),0) from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '30 days'),
  'cap_day', v2_num('v2.spend_cap_sar_daily', 200), 'cap_month', v2_num('v2.spend_cap_sar_monthly', 1000)); end $$;

-- ===== إعدادات إدارة بحدود مخزنة (بلا تعديل كود) =====
create table if not exists public.v2_setting_bounds (key text primary key, lo numeric not null, hi numeric not null, grp text not null default 'general', note text);
alter table public.v2_setting_bounds enable row level security; revoke all on public.v2_setting_bounds from anon, authenticated;
insert into public.v2_setting_bounds (key, lo, hi, grp, note) values
 ('v2.wev_gap_h',0,48,'events','ساعات الهدوء بين الأحداث العالمية'),('v2.season_award_1',0,1000000,'season','جائزة المركز 1'),('v2.season_award_2',0,1000000,'season','جائزة المركز 2'),('v2.season_award_3',0,1000000,'season','جائزة المركز 3'),
 ('v2.season_min_empires',1,200,'season','حد أدنى للمشاركين لصرف الجوائز'),('v2.alert_tour_pct',0.1,1,'alerts','نسبة امتلاء السياحة للتنبيه'),('v2.spend_cap_sar_daily',0,5000,'shop','سقف الإنفاق اليومي'),('v2.spend_cap_sar_monthly',0,50000,'shop','سقف الإنفاق الشهري'),
 ('v2.sub_max_days',30,730,'shop','أقصى مدة اشتراك'),('v2.tour_cap_h',1,72,'tourism',null),('v2.sport_cost',0,100000,'sport',null),('v2.sport_cd_min',0,1440,'sport',null),('v2.sport_day_max',1,50,'sport',null),('v2.sport_prize',0,100000,'sport',null),
 ('v2.vip_prod_bonus',0,0.2,'shop',null),('v2.royal_prod_bonus',0,0.2,'shop',null),('v2.royal_tax_bonus',0,0.2,'shop',null) on conflict (key) do nothing;
create or replace function public.v2_admin_setting_put(p_key text, p_value numeric, p_reason text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members; b v2_setting_bounds; old jsonb;
begin m := _admin_require('economy.settings'); perform _admin_reason(p_reason);
 select * into b from v2_setting_bounds where key = p_key; if not found then raise exception 'KEY_NOT_ALLOWED'; end if;
 if p_value < b.lo or p_value > b.hi then raise exception 'VALUE_OUT_OF_RANGE'; end if;
 select value into old from game_settings where key = p_key;
 insert into game_settings (key, value) values (p_key, to_jsonb(p_value)) on conflict (key) do update set value = excluded.value;
 perform _admin_audit('v2.setting.put', 'setting', p_key, old, to_jsonb(p_value), p_reason); return jsonb_build_object('ok', true); end $$;
create or replace function public.v2_admin_settings_list() returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare m admin_members;
begin m := _admin_require('economy.settings');
 return coalesce((select jsonb_agg(jsonb_build_object('key', b.key, 'lo', b.lo, 'hi', b.hi, 'grp', b.grp, 'note', b.note, 'value', (select value from game_settings g where g.key = b.key)) order by b.grp, b.key) from v2_setting_bounds b), '[]'); end $$;
do $$ declare f text; begin
 foreach f in array array['v2_purchase_history()','v2_admin_setting_put(text,numeric,text)','v2_admin_settings_list()'] loop
  execute format('revoke all on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f); end loop;
end $$;
commit;
