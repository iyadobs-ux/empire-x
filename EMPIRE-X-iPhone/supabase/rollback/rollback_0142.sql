-- rollback_0142 — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. تُنفَّذ كمعاملة واحدة. يجب تنفيذه قبل rollback_0141 وrollback_0140.
begin;
-- (أ) إزالة تغليف تحديد المعدل وإعادة الأسماء الأصلية
do $$ declare t record; begin
 for t in select * from (values ('v2_attack','uuid,jsonb,text'),('v2_trade_post','text,bigint,bigint'),('v2_trade_buy','bigint'),('v2_aid_send','uuid,text,bigint'),('v2_purchase_start','text,text'),('v2_gems_speedup','integer'),('v2_treaty_propose','uuid')) x(fn,types) loop
  if to_regprocedure(format('public.%s_rl_core(%s)',t.fn,t.types)) is not null then
    execute format('drop function public.%s(%s)',t.fn,t.types);
    execute format('alter function public.%s_rl_core(%s) rename to %s',t.fn,t.types,t.fn);
    execute format('revoke all on function public.%s(%s) from public, anon',t.fn,t.types);
    execute format('grant execute on function public.%s(%s) to authenticated',t.fn,t.types);
  end if; end loop; end $$;
-- (ب) إزالة المحفزات والدوال المساعدة (جدول v2_rl_hits والإعدادات تبقى — بلا أثر والأعلام معطّلة)
drop trigger if exists v2_shop_defs_chk on public.v2_shop_defs; drop trigger if exists v2_purchases_receipt on public.v2_purchases;
drop function if exists public.v2_shop_defs_chk(); drop function if exists public.v2_purchases_receipt(); drop function if exists public.v2_grant_ok(jsonb);
-- (ج) إعدادات اللوحة القديمة: إعادة النسخة السابقة من admin_set_setting(2 args) ؛ حذف الجديدة
drop function if exists public.admin_set_setting(text,jsonb,text); drop function if exists public.admin_settings_bounded(); drop function if exists public.v2_rl_check(text,int,int);
CREATE OR REPLACE FUNCTION public.admin_set_setting(p_key text, p_value jsonb) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $f$
declare v numeric; lo numeric; hi numeric; old jsonb;
begin perform public.admin_guard();
  select value into old from public.game_settings where key=p_key;
  if old is null then raise exception 'UNKNOWN_SETTING'; end if;
  begin v:=(p_value#>>'{}')::numeric; exception when others then raise exception 'BAD_VALUE'; end;
  select b[1],b[2] into lo,hi from (select case p_key
    when 'stock_daily_vol' then array[10000,5000000] when 'stock_max_hold' then array[100,50000] when 'stock_max_qty' then array[1,5000]
    when 'stock_slip' then array[0.005,0.2] when 'stock_halt' then array[0.1,0.9] when 'perf_step' then array[0.01,0.15]
    when 'stock_min_hold_sec' then array[0,3600] when 'stock_refresh_sec' then array[60,3600] when 'first_save_res_max' then array[1000,50000]
    when 'econ_enforce_shares' then array[0,1] when 'res_max_hourly' then array[1,1000000] when 'res_burst' then array[1,1000000]
    when 'dia_free_daily' then array[0,100000] when 'max_state_bytes' then array[100000,10000000] when 'max_clock_skew_sec' then array[10,86400]
    else array[0,1e12] end::numeric[] b) x;
  if v<lo or v>hi then raise exception 'OUT_OF_RANGE:%..%',lo,hi; end if;
  update public.game_settings set value=to_jsonb(v) where key=p_key;
  insert into public.audit_log(actor,action,detail) values(auth.uid(),'set_setting',jsonb_build_object('key',p_key,'before',old,'after',to_jsonb(v)));
end $f$;
revoke all on function public.admin_set_setting(text,jsonb) from public, anon; grant execute on function public.admin_set_setting(text,jsonb) to authenticated;
-- (د) الدوال المعدَّلة تعود لتعريفاتها السابقة (قبل 0142)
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
CREATE OR REPLACE FUNCTION public.log_error(p_msg text, p_ctx jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if auth.uid() is null then return; end if;
  if (select count(*) from public.error_log where user_id=auth.uid() and created_at>now()-interval '1 minute')>20 then return; end if;
  insert into public.error_log(user_id,message,context) values(auth.uid(),left(p_msg,500),p_ctx);
end $function$
;

revoke all on function public.v2_purchase_confirm(bigint,text) from public, anon; grant execute on function public.v2_purchase_confirm(bigint,text) to authenticated;
revoke all on function public.log_error(text,jsonb) from public, anon; grant execute on function public.log_error(text,jsonb) to authenticated;
-- لا تُستعاد تلقائيًا (بقرار): (1) سحب صلاحيات anon من الجداول/التسلسلات/الدوال (2) الصلاحيات الافتراضية للكائنات المستقبلية (3) فهرس error_log_user_ts_idx (4) صفوف v2_setting_bounds المضافة وجدول v2_rl_hits والمفاتيح v2.rl_* وv2.sandbox_confirm_ok.
commit;
