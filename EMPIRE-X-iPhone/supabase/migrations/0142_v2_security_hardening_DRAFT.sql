-- 0142_v2_security_hardening_DRAFT — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. تُنفَّذ كمعاملة واحدة.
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
-- (4) v2_purchase_confirm
CREATE OR REPLACE FUNCTION public.v2_purchase_confirm(p_id bigint, p_receipt text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare uid uuid := auth.uid(); r v2_purchases; d v2_shop_defs; k text; v numeric; kd text; base timestamptz; fin timestamptz; mx int := v2_num('v2.sub_max_days', 365)::int; begin
  if v2_num('v2.sandbox_payments',1) <> 1 or v2_num('v2.real_payments',0) <> 0 then raise exception 'PAYMENTS_DISABLED'; end if; -- 0142: التأكيد الذاتي بإيصال العميل مسموح في وضع الـSandbox فقط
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
-- (5) log_error
CREATE OR REPLACE FUNCTION public.log_error(p_msg text, p_ctx jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if auth.uid() is null then return; end if;
  if (select count(*) from public.error_log where user_id=auth.uid() and created_at>now()-interval '1 minute')>20 then return; end if;
  if p_ctx is not null and pg_column_size(p_ctx)>4096 then p_ctx:=jsonb_build_object('truncated',true); end if; -- 0142: سقف حجم السياق
  insert into public.error_log(user_id,message,context) values(auth.uid(),left(p_msg,500),p_ctx);
end $function$
;
revoke all on function public.v2_purchase_confirm(bigint,text) from public, anon; grant execute on function public.v2_purchase_confirm(bigint,text) to authenticated;
revoke all on function public.log_error(text,jsonb) from public, anon; grant execute on function public.log_error(text,jsonb) to authenticated;
commit;
