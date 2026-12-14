-- 0132: المتجر التجريبي المتكامل (Sandbox فقط، لا دفع حقيقي) + سقف التسريع 180 د/يوم على الخادم.
-- ما يُباع: راحة وخيارات (جواهر، تسريع محدود، VIP/ملكي، المستشار، مظاهر، تذكرة موسم، عروض موسمية) — لا قوة عسكرية ولا انتصارات ولا حماية بلا حدود.
begin;
update public.game_settings set value='180' where key='v2.speedup_daily_max_min';
insert into public.game_settings (key,value) values ('v2.speedup_daily_max_min','180') on conflict (key) do nothing;
alter table public.v2_shop_defs drop constraint if exists v2_shop_defs_kind_check;
alter table public.v2_shop_defs add constraint v2_shop_defs_kind_check check (kind in ('gems','speedup','vip','royal','cosmetic','advisor','skin','pass','offer'));
alter table public.v2_subs drop constraint if exists v2_subs_kind_check;
alter table public.v2_subs add constraint v2_subs_kind_check check (kind in ('vip','royal','advisor'));
alter table public.v2_shop_defs add column if not exists avail_from timestamptz, add column if not exists avail_to timestamptz;
create table if not exists public.v2_entitlements (empire_id uuid not null references public.empires(id) on delete cascade, kind text not null, code text not null,
  purchase_id bigint, granted_at timestamptz not null default now(), primary key (empire_id, kind, code));
alter table public.v2_entitlements enable row level security;
drop policy if exists ent_own on public.v2_entitlements; create policy ent_own on public.v2_entitlements for select to authenticated using (empire_id = public.v2_my_empire());
revoke all on public.v2_entitlements from anon, authenticated; grant select on public.v2_entitlements to authenticated;
insert into public.v2_shop_defs (code,kind,name_ar,name_en,price_sar,grants,daily_limit,enabled,sort) values
 ('advisor_30','advisor','المستشار (30 يومًا)','Advisor (30 days)',14.99,'{"advisor_days":30}',1,true,7),
 ('skin_gold','skin','مظهر المدينة الذهبية','Golden city skin',9.99,'{"skin":"gold_city"}',1,true,8),
 ('season_pass_1','pass','تذكرة الموسم 1','Season 1 pass',19.99,'{"pass":"s1"}',1,true,9)
on conflict (code) do nothing;
insert into public.v2_shop_defs (code,kind,name_ar,name_en,price_sar,grants,daily_limit,enabled,sort,avail_from,avail_to) values
 ('offer_season_1','offer','عرض الموسم (محدود)','Seasonal offer',7.99,'{"gems":300}',1,true,10,now()-interval '1 day',now()+interval '30 days')
on conflict (code) do nothing;

CREATE OR REPLACE FUNCTION public.v2_shop_list()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare eid uuid := v2_my_empire(); begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  return jsonb_build_object('sandbox', v2_num('v2.sandbox_payments',1) = 1, 'real', false, 'note', 'Sandbox/Mock — أسعار تجريبية غير نهائية',
   'products', coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object('left_today', greatest(0, d.daily_limit - (select count(*) from v2_purchases p where p.empire_id = eid and p.product = d.code and p.status = 'paid' and p.created_at > now() - interval '24 hours'))) order by d.sort) from v2_shop_defs d where d.enabled and (d.avail_from is null or d.avail_from <= now()) and (d.avail_to is null or d.avail_to > now())), '[]'),
   'entitlements', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'code', code)) from v2_entitlements where empire_id = eid), '[]'), 'subs', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'ends_at', ends_at)) from v2_subs where empire_id = eid and ends_at > now()), '[]')); end $function$
;

CREATE OR REPLACE FUNCTION public.v2_purchase_start(p_product text, p_idem text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); eid uuid := v2_my_empire(); d v2_shop_defs; r v2_purchases; spent numeric; used int; begin
  if uid is null or eid is null then raise exception 'NO_EMPIRE'; end if;
  if p_idem is null or length(p_idem) < 8 then raise exception 'IDEM_REQUIRED'; end if;
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 then raise exception 'PAYMENTS_DISABLED'; end if;
  select * into r from v2_purchases where user_id = uid and idem = p_idem; if found then return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end if;
  select * into d from v2_shop_defs where code = p_product and enabled; if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  if (d.avail_from is not null and d.avail_from > now()) or (d.avail_to is not null and d.avail_to <= now()) then raise exception 'OFFER_EXPIRED'; end if;
  if d.grants ? 'skin' and exists (select 1 from v2_entitlements where empire_id = eid and kind = 'skin' and code = d.grants->>'skin') then raise exception 'ALREADY_OWNED'; end if;
  if d.grants ? 'pass' and exists (select 1 from v2_entitlements where empire_id = eid and kind = 'pass' and code = d.grants->>'pass') then raise exception 'ALREADY_OWNED'; end if;
  perform pg_advisory_xact_lock(hashtext('buy' || uid::text));
  select count(*) into used from v2_purchases where empire_id = eid and product = p_product and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if used >= d.daily_limit then raise exception 'DAILY_LIMIT'; end if;
  select coalesce(sum(amount_sar),0) into spent from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '24 hours';
  if spent + d.price_sar > v2_num('v2.spend_cap_sar_daily', 200) then raise exception 'SPEND_CAP'; end if;
  select coalesce(sum(amount_sar),0) into spent from v2_purchases where user_id = uid and status in ('paid','pending') and created_at > now() - interval '30 days';
  if spent + d.price_sar > v2_num('v2.spend_cap_sar_monthly', 1000) then raise exception 'SPEND_CAP'; end if;
  insert into v2_purchases (empire_id, user_id, product, amount_sar, receipt, idem) values (eid, uid, p_product, d.price_sar, md5(random()::text || clock_timestamp()::text || uid::text), p_idem) returning * into r;
  return jsonb_build_object('id', r.id, 'receipt', r.receipt, 'status', r.status); end $function$
;

CREATE OR REPLACE FUNCTION public.v2_purchase_confirm(p_id bigint, p_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt <> p_receipt or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  for k, v in select key, case when key in ('skin','pass') then 0 else value::numeric end from jsonb_each_text(d.grants) loop
    if k in ('skin','pass') then
      insert into v2_entitlements (empire_id, kind, code, purchase_id) values (r.empire_id, k, d.grants->>k, r.id) on conflict do nothing;
    elsif k in ('vip_days','royal_days','advisor_days') then
      kd := case k when 'vip_days' then 'vip' when 'advisor_days' then 'advisor' else 'royal' end; base := greatest(now(), coalesce((select ends_at from v2_subs where empire_id = r.empire_id and kind = kd), now()));
      fin := least(base + make_interval(days => v::int), now() + make_interval(days => mx));
      insert into v2_subs (empire_id, kind, ends_at) values (r.empire_id, kd, fin) on conflict (empire_id, kind) do update set ends_at = excluded.ends_at;
      if kd = 'vip' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), 'sub:vip', fin); end if;
      if kd = 'royal' then perform v2_fx_put(r.empire_id, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), 'sub:royal_p', fin); perform v2_fx_put(r.empire_id, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), 'sub:royal_t', fin); end if;
    else update empire_resources set amount = amount + v where empire_id = r.empire_id and res_code = k; end if;
  end loop;
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $function$
;


-- استرجاع المشتريات: يعيد المزايا المستحقة (اشتراكات/مظاهر/تذكرة) دون إعادة تسليم أي موارد
create or replace function public.v2_purchase_restore() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); fin timestamptz;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  select ends_at into fin from v2_subs where empire_id = eid and kind = 'vip' and ends_at > now();
  if fin is not null then perform v2_fx_put(eid, 'mod.prod_mult', v2_num('v2.vip_prod_bonus',0.05), 'sub:vip', fin); end if;
  select ends_at into fin from v2_subs where empire_id = eid and kind = 'royal' and ends_at > now();
  if fin is not null then perform v2_fx_put(eid, 'mod.prod_mult', v2_num('v2.royal_prod_bonus',0.10), 'sub:royal_p', fin); perform v2_fx_put(eid, 'mod.tax_mult', v2_num('v2.royal_tax_bonus',0.10), 'sub:royal_t', fin); end if;
  return jsonb_build_object('ok', true,
    'subs', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'ends_at', ends_at)) from v2_subs where empire_id = eid and ends_at > now()), '[]'),
    'entitlements', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'code', code)) from v2_entitlements where empire_id = eid), '[]'),
    'paid_count', (select count(*) from v2_purchases where empire_id = eid and status = 'paid'));
end $$;

-- تقرير المستشار (راحة فقط، يتطلب اشتراكًا فعّالًا): توصيات من حالة الإمبراطورية
create or replace function public.v2_advisor_report() returns jsonb language plpgsql security definer set search_path = public as $$
declare eid uuid := v2_my_empire(); tips jsonb := '[]'; s empire_state; r record; nq int; cap numeric;
begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  if not exists (select 1 from v2_subs where empire_id = eid and kind = 'advisor' and ends_at > now()) then raise exception 'ADVISOR_REQUIRED'; end if;
  select * into s from empire_state where empire_id = eid;
  select count(*) into nq from build_queue where empire_id = eid and state = 'active';
  if nq = 0 then tips := tips || jsonb_build_array(jsonb_build_object('k','idle_queue','ar','طابور البناء فارغ — ابدأ بناءً الآن')); end if;
  for r in select res_code, amount from empire_resources where empire_id = eid and res_code in ('gold','food','wood','stone','iron') loop
    cap := v2_cap(eid, r.res_code);
    if cap is not null and cap > 0 and r.amount >= cap * 0.9 then tips := tips || jsonb_build_array(jsonb_build_object('k','storage_full','res',r.res_code,'ar','المخزن قارب الامتلاء: '||r.res_code||' — ارفع المستودع أو أنفق')); end if;
  end loop;
  if s.protection_state in ('active','expiring') and s.protection_ends_at < now() + interval '24 hours' then tips := tips || jsonb_build_array(jsonb_build_object('k','protection_ending','ar','حماية المبتدئين تنتهي خلال 24 ساعة')); end if;
  return jsonb_build_object('ok', true, 'tips', tips, 'at', now());
end $$;
revoke all on function public.v2_purchase_restore(), public.v2_advisor_report() from public, anon;
grant execute on function public.v2_purchase_restore(), public.v2_advisor_report() to authenticated;
revoke all on function public.v2_purchase_start(text,text), public.v2_purchase_confirm(bigint,text), public.v2_shop_list() from public, anon;
grant execute on function public.v2_purchase_start(text,text), public.v2_purchase_confirm(bigint,text), public.v2_shop_list() to authenticated;
commit;
