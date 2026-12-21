-- 0145 (مسودة محلية — لا تُطبَّق دون مراجعة وموافقة مستقلة)
-- توحيد «المتبقي اليوم» في v2_shop_list مع شرط v2_purchase_start: الحد اليومي يحسب paid + pending (المرفوض/المسترد failed/refunded لا يُحسب)،
-- لنفس الحساب (empire_id) ونفس المنتج ونفس نافذة 24 ساعة. قبل ذلك كان العرض يحسب paid فقط فيظهر زر شراء ثم يُرفض بـ DAILY_LIMIT.
-- لا تغيير في أي دالة أخرى ولا في الصلاحيات (CREATE OR REPLACE يحفظها). لا لمس للأعلام.
begin;
create or replace function public.v2_shop_list() returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare eid uuid := v2_my_empire(); begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  return jsonb_build_object('sandbox', v2_num('v2.sandbox_payments',1) = 1, 'real', false, 'note', 'Sandbox/Mock — أسعار تجريبية غير نهائية',
   'products', coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object('left_today', greatest(0, d.daily_limit - (select count(*) from v2_purchases p where p.empire_id = eid and p.product = d.code and p.status in ('paid','pending') and p.created_at > now() - interval '24 hours'))) order by d.sort) from v2_shop_defs d where d.enabled and (d.avail_from is null or d.avail_from <= now()) and (d.avail_to is null or d.avail_to > now())), '[]'),
   'entitlements', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'code', code)) from v2_entitlements where empire_id = eid), '[]'), 'subs', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'ends_at', ends_at)) from v2_subs where empire_id = eid and ends_at > now()), '[]')); end $function$;
commit;
