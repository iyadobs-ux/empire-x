-- EMPIRE X — 0005: مزامنة موارد الهدايا مع حالة الخادم (تحديث تدريجي آمن؛ لا يحذف أي جدول أو بيانات)
-- المشكلة: claim_gift كانت تضيف الألماس على الخادم فقط، بينما تضيف الواجهة موارد الهدية (ذهب، غذاء...) محليًا.
-- فإذا تجاوزت الهدية حد النمو المسموح (res_burst) رُفض الحفظ التالي للاعب البريء وسُجّلت عليه مخالفة.
-- الإصلاح: تُضاف موارد الهدية الرقمية أيضًا إلى الحالة المحفوظة على الخادم، فيصبح فحص النمو في save_state محسوبًا بعد الهدية.
-- يُشغَّل بعد 0001..0004. آمن لإعادة التشغيل.

create or replace function public.claim_gift(p_gift uuid) returns jsonb language plpgsql security definer set search_path=public as $$
declare g public.gifts; d int; k text; v numeric;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  select * into g from public.gifts where id=p_gift and (user_id=auth.uid() or user_id is null) and (expires_at is null or expires_at>now());
  if not found then raise exception 'NO_GIFT'; end if;
  begin insert into public.gift_claims(gift_id,user_id) values(p_gift,auth.uid()); exception when unique_violation then raise exception 'ALREADY_CLAIMED'; end;
  d:=coalesce((g.payload->>'dia')::int,0);
  if d>0 then update public.server_players set diamonds=diamonds+d where user_id=auth.uid() and (g.server_id is null or server_id=g.server_id); end if;
  -- موارد الهدية: نفس قاعدة الواجهة (تُضاف فقط للموارد الموجودة في الحالة، وبقيم رقمية موجبة)
  if jsonb_typeof(g.payload)='object' then
    for k in select key from jsonb_each(g.payload) where key<>'dia' and jsonb_typeof(value)='number' loop
      v:=(g.payload->>k)::numeric;
      if v>0 then
        update public.server_players
           set state=jsonb_set(state,array['res',k],to_jsonb(coalesce((state->'res'->>k)::numeric,0)+v),false)
         where user_id=auth.uid() and (g.server_id is null or server_id=g.server_id)
           and state is not null and jsonb_typeof(state->'res')='object' and (state->'res') ? k;
      end if;
    end loop;
  end if;
  return g.payload;
end $$;

revoke execute on function public.claim_gift(uuid) from public, anon;
grant execute on function public.claim_gift(uuid) to authenticated, service_role;
