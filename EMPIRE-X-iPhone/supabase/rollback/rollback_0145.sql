-- تراجع 0145: يعيد v2_shop_list إلى تعريف 0132 (left_today من paid فقط).
begin;
create or replace function public.v2_shop_list() returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare eid uuid := v2_my_empire(); begin
  if eid is null then raise exception 'NO_EMPIRE'; end if;
  return jsonb_build_object('sandbox', v2_num('v2.sandbox_payments',1) = 1, 'real', false, 'note', 'Sandbox/Mock — أسعار تجريبية غير نهائية',
   'products', coalesce((select jsonb_agg(to_jsonb(d) || jsonb_build_object('left_today', greatest(0, d.daily_limit - (select count(*) from v2_purchases p where p.empire_id = eid and p.product = d.code and p.status = 'paid' and p.created_at > now() - interval '24 hours'))) order by d.sort) from v2_shop_defs d where d.enabled and (d.avail_from is null or d.avail_from <= now()) and (d.avail_to is null or d.avail_to > now())), '[]'),
   'entitlements', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'code', code)) from v2_entitlements where empire_id = eid), '[]'), 'subs', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'ends_at', ends_at)) from v2_subs where empire_id = eid and ends_at > now()), '[]')); end $function$;
commit;
