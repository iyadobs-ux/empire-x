-- 0142_v2_security_hardening_DRAFT — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. تُنفَّذ كمعاملة واحدة.
-- يجب تطبيقها بعد 0140 و0141 (تغليف تحديد المعدل يُتخطّى بإشعار إن لم تكونا مطبّقتين؛ أعد التطبيق بعدهما — idempotent).
-- كل الأعلام الجديدة معطّلة افتراضيًا: v2.rl_on=0, v2.sandbox_confirm_ok=0.
begin;
-- (1) anon: لا وصول لأي جدول/تسلسل (سياسة servers تستدعي is_admin() المسحوبة من anon أصلًا فالقراءة كانت تفشل) — على Staging تمنح الصلاحيات الافتراضية anon=SELECT على الجداول (RLS تحجبها، لكنها طبقة دفاع ناقصة)
do $$ declare r record; begin
  for r in select c.oid::regclass as t, c.relkind k from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p','v','m','S') loop
    if r.k='S' then execute format('revoke all on sequence %s from anon', r.t);
    else execute format('revoke all on table %s from anon', r.t); end if;
  end loop;
end $$;
-- (2) صلاحيات افتراضية للكائنات المستقبلية التي ينشئها postgres
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke all on functions from anon;
-- (3) الدوال: لا تنفيذ لـanon إلا game_status
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname<>'game_status' loop
    execute format('revoke execute on function %s from anon, public', r.f); end loop; end $$;
-- (3ب) النوى الداخلية (*_core): service_role كان يحتفظ بالتنفيذ على v2_attack_core وv2_settle_core و_trade_stock_core — تُستدعى من دوال DEFINER فقط
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '_core$' loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.f); end loop; end $$;
-- (4) F4: إعدادات اللوحة القديمة — قائمة مفاتيح معتمدة بحدود مستقلة لكل مفتاح، سبب إلزامي، تدقيق غير قابل للتعديل
insert into public.v2_setting_bounds (key, lo, hi, grp, note) values
 ('stock_daily_vol',10000,5000000,'legacy',null),('stock_max_hold',100,50000,'legacy',null),('stock_max_qty',1,5000,'legacy',null),('stock_slip',0.005,0.2,'legacy',null),
 ('stock_halt',0.1,0.9,'legacy',null),('perf_step',0.01,0.15,'legacy',null),('stock_min_hold_sec',0,3600,'legacy',null),('stock_refresh_sec',60,3600,'legacy',null),
 ('stock_depth',1000,10000000,'legacy',null),('first_save_res_max',1000,50000,'legacy',null),('res_max_hourly',1,1000000,'legacy',null),('res_burst',1,1000000,'legacy',null),
 ('dia_free_daily',0,100000,'legacy',null),('max_state_bytes',100000,10000000,'legacy',null),('max_clock_skew_sec',10,86400,'legacy',null),
 ('gift_cap_each',0,100000,'legacy',null),('gift_cap_daily',0,500000,'legacy',null),('gift_min_age_hours',0,720,'legacy',null),('msg_rate_10s',1,100,'legacy',null),
 ('notify_marketing_weekly',0,14,'legacy',null),('notify_player_daily',0,50,'legacy',null),('offer_hours',1,168,'legacy',null),
 ('admin_balance_max',0,1000000,'legacy',null),('admin_rate_sensitive_hour',1,1000,'legacy',null),
 ('v2.rl_on',0,1,'security','تحديد معدل RPC الاقتصاد (0=معطّل)'),('v2.rl_max_attack',1,1000,'security',null),('v2.rl_max_trade_post',1,1000,'security',null),('v2.rl_max_trade_buy',1,1000,'security',null),
 ('v2.rl_max_aid_send',1,1000,'security',null),('v2.rl_max_purchase_start',1,1000,'security',null),('v2.rl_max_purchase_confirm',1,1000,'security',null),('v2.rl_max_gems_speedup',1,1000,'security',null),('v2.rl_max_treaty',1,1000,'security',null)
 on conflict (key) do nothing;
-- مفاتيح غير مدرجة عمدًا (لا تُعدَّل من أي لوحة): econ_enforce_shares, admin_require_mfa, legacy_admin_flag, last_backup_at, v2.sandbox_payments, v2.real_payments, v2.sandbox_confirm_ok
insert into public.game_settings (key, value) values ('v2.rl_on','0'),('v2.sandbox_confirm_ok','0'),('v2.rl_max_attack','20'),('v2.rl_max_trade_post','30'),('v2.rl_max_trade_buy','30'),('v2.rl_max_aid_send','30'),
 ('v2.rl_max_purchase_start','10'),('v2.rl_max_purchase_confirm','20'),('v2.rl_max_gems_speedup','20'),('v2.rl_max_treaty','20') on conflict (key) do nothing;
-- النسخة ذات الوسيطين لم تعد تعدّل شيئًا (تفشل بوضوح لأي عميل قديم)
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
begin perform public.admin_guard(); raise exception 'REASON_REQUIRED'; end $f$;
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb, p_reason text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
declare v numeric; b public.v2_setting_bounds; old jsonb; why text;
begin perform public.admin_guard(); why := public._admin_reason(p_reason);
  select * into b from public.v2_setting_bounds where key = p_key; if not found then raise exception 'KEY_NOT_ALLOWED'; end if;
  select value into old from public.game_settings where key = p_key; if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  if jsonb_typeof(p_value) is distinct from 'number' then raise exception 'BAD_VALUE'; end if;
  v := (p_value#>>'{}')::numeric;
  if v is null or v = 'NaN'::numeric or v < b.lo or v > b.hi then raise exception 'OUT_OF_RANGE:%..%', b.lo, b.hi; end if;
  update public.game_settings set value = to_jsonb(v) where key = p_key;
  perform public._admin_audit('legacy.setting.set','setting',p_key,old,to_jsonb(v),why);
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v),'reason',why));
end $f$;
-- قراءة للوحة القديمة: القيمة + الحدود + هل هي قابلة للتعديل
CREATE OR REPLACE FUNCTION public.admin_settings_bounded() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
begin perform public.admin_guard();
 return coalesce((select jsonb_agg(jsonb_build_object('key',g.key,'value',g.value,'lo',b.lo,'hi',b.hi,'editable',b.key is not null) order by g.key) from public.game_settings g left join public.v2_setting_bounds b on b.key=g.key),'[]'); end $f$;
revoke all on function public.admin_set_setting(text,jsonb), public.admin_set_setting(text,jsonb,text), public.admin_settings_bounded() from public, anon;
grant execute on function public.admin_set_setting(text,jsonb), public.admin_set_setting(text,jsonb,text), public.admin_settings_bounded() to authenticated;

-- (5) F2: التأكيد الذاتي بإيصال العميل — Sandbox فقط + اشتراك صريح (v2.sandbox_confirm_ok=1 لا يُعدَّل من أي لوحة)، قائمة بيضاء لمفاتيح المنح، إيصالات غير قابلة للتخمين
create or replace function public.v2_grant_ok(p_grants jsonb) returns boolean language sql immutable set search_path to 'public' as $f$
 select p_grants is not null and jsonb_typeof(p_grants)='object' and not exists (
  select 1 from jsonb_each(p_grants) e where not (
   (e.key in ('skin','pass') and jsonb_typeof(e.value)='string' and length(e.value#>>'{}') between 1 and 40)
   or (e.key in ('vip_days','royal_days','advisor_days') and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 365)
   or (e.key='gems' and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 100000)
   or (e.key='speedup_min' and jsonb_typeof(e.value)='number' and (e.value#>>'{}')::numeric between 1 and 1440))) $f$;
create or replace function public.v2_shop_defs_chk() returns trigger language plpgsql set search_path to 'public' as $f$
begin if not public.v2_grant_ok(new.grants) then raise exception 'GRANT_KEY_FORBIDDEN'; end if; return new; end $f$;
drop trigger if exists v2_shop_defs_chk on public.v2_shop_defs;
create trigger v2_shop_defs_chk before insert or update of grants on public.v2_shop_defs for each row execute function public.v2_shop_defs_chk();
create or replace function public.v2_purchases_receipt() returns trigger language plpgsql set search_path to 'public' as $f$
begin new.receipt := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); return new; end $f$;
drop trigger if exists v2_purchases_receipt on public.v2_purchases;
create trigger v2_purchases_receipt before insert on public.v2_purchases for each row execute function public.v2_purchases_receipt();

-- (6) تحديد معدل: نافذة منزلقة لكل (مستخدم، دلو). معطّل افتراضيًا (v2.rl_on=0). الطلبات الفاشلة تُعاد معاملتها فلا تُحتسب (حدّ صريح).
create table if not exists public.v2_rl_hits (user_id uuid not null, bucket text not null, ts timestamptz not null default clock_timestamp());
create index if not exists v2_rl_hits_idx on public.v2_rl_hits (user_id, bucket, ts);
alter table public.v2_rl_hits enable row level security; revoke all on public.v2_rl_hits from public, anon, authenticated;
create or replace function public.v2_rl_check(p_bucket text, p_default int default 30, p_win int default 60) returns void language plpgsql security definer set search_path to 'public','pg_temp' as $f$
declare uid uuid := auth.uid(); mx int; n int;
begin if uid is null or public.v2_num('v2.rl_on',0) <> 1 then return; end if;
  mx := public.v2_num('v2.rl_max_'||p_bucket, p_default)::int;
  perform pg_advisory_xact_lock(hashtext('rl'||uid::text||p_bucket));
  delete from public.v2_rl_hits where user_id = uid and bucket = p_bucket and ts < clock_timestamp() - make_interval(secs => p_win);
  select count(*) into n from public.v2_rl_hits where user_id = uid and bucket = p_bucket;
  if n >= mx then raise exception 'RATE_LIMITED'; end if;
  insert into public.v2_rl_hits (user_id, bucket) values (uid, p_bucket); end $f$;
revoke all on function public.v2_rl_check(text,int,int) from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.v2_purchase_confirm(p_id bigint, p_receipt text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  if uid is null then raise exception 'AUTH_REQUIRED'; end if;
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 or v2_num('v2.sandbox_confirm_ok',0) <> 1 then raise exception 'PAYMENTS_DISABLED'; end if;
  perform public.v2_rl_check('purchase_confirm', 20, 60);
  select * into r from v2_purchases where id = p_id and user_id = uid for update; if not found then raise exception 'PURCHASE_NOT_FOUND'; end if;
  if r.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if r.status <> 'pending' or r.receipt is distinct from p_receipt or p_receipt is null or r.created_at < now() - interval '30 minutes' then raise exception 'RECEIPT_INVALID'; end if;
  select * into d from v2_shop_defs where code = r.product;
  if not found or not public.v2_grant_ok(d.grants) then raise exception 'GRANT_KEY_FORBIDDEN'; end if;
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
  update v2_purchases set status = 'paid', paid_at = now() where id = r.id; return jsonb_build_object('ok', true); end $function$;
revoke all on function public.v2_purchase_confirm(bigint,text) from public, anon; grant execute on function public.v2_purchase_confirm(bigint,text) to authenticated;

-- (7) تغليف RPC الاقتصاد الحساسة بتحديد المعدل (يتطلب 0141). النواة تُعاد تسميتها *_rl_core وتُغلق عن كل الأدوار.
do $$ declare t record; begin
 if to_regprocedure('public.v2_trade_post_core(text,bigint,bigint)') is null or to_regprocedure('public.v2_attack_core(uuid,jsonb,text)') is null then
   raise notice '0142: تغليف تحديد المعدل مُتخطّى (0140/0141 غير مطبّقتين) — أعد تطبيق 0142 بعدهما'; return; end if;
 for t in select * from (values
  ('v2_attack','uuid,jsonb,text','p_target uuid, p_troops jsonb, p_idem text','p_target, p_troops, p_idem','attack',20),
  ('v2_trade_post','text,bigint,bigint','p_res text, p_n bigint, p_price bigint','p_res, p_n, p_price','trade_post',30),
  ('v2_trade_buy','bigint','p_id bigint','p_id','trade_buy',30),
  ('v2_aid_send','uuid,text,bigint','p_to uuid, p_res text, p_n bigint','p_to, p_res, p_n','aid_send',30),
  ('v2_purchase_start','text,text','p_product text, p_idem text','p_product, p_idem','purchase_start',10),
  ('v2_gems_speedup','integer','p_gems integer','p_gems','gems_speedup',20),
  ('v2_treaty_propose','uuid','p_target uuid','p_target','treaty',20)) x(fn,types,args,call,bucket,def) loop
  if to_regprocedure(format('public.%s_rl_core(%s)',t.fn,t.types)) is null then
    execute format('alter function public.%s(%s) rename to %s_rl_core',t.fn,t.types,t.fn);
    execute format('create function public.%s(%s) returns jsonb language plpgsql security definer set search_path to public, pg_temp as $b$ begin perform public.v2_rl_check(%L,%s,60); return public.%s_rl_core(%s); end $b$',t.fn,t.args,t.bucket,t.def,t.fn,t.call);
    execute format('revoke all on function public.%s_rl_core(%s) from public, anon, authenticated, service_role',t.fn,t.types);
    execute format('revoke all on function public.%s(%s) from public, anon',t.fn,t.types);
    execute format('grant execute on function public.%s(%s) to authenticated',t.fn,t.types);
  end if;
 end loop; end $$;

create index if not exists error_log_user_ts_idx on public.error_log (user_id, created_at);
-- (8) log_error: سقف حجم السياق (4KB) + معدل: 20/دقيقة و200/ساعة و1000/يوم لكل مستخدم + سقف طول الرسالة
CREATE OR REPLACE FUNCTION public.log_error(p_msg text, p_ctx jsonb DEFAULT NULL::jsonb)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
declare uid uuid := auth.uid();
begin
  if uid is null or p_msg is null then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 minute')>=20 then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 hour')>=200 then return; end if;
  if (select count(*) from public.error_log where user_id=uid and created_at>now()-interval '1 day')>=1000 then return; end if;
  if p_ctx is not null and pg_column_size(p_ctx)>4096 then p_ctx:=jsonb_build_object('truncated',true); end if;
  insert into public.error_log(user_id,message,context) values(uid,left(p_msg,500),p_ctx);
end $function$;
revoke all on function public.log_error(text,jsonb) from public, anon; grant execute on function public.log_error(text,jsonb) to authenticated;
commit;
