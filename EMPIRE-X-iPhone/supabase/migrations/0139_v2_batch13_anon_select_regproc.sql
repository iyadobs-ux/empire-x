-- 0139 (الدفعة 13): (1) تحويل v2_b8_acl_backup.fn من regprocedure إلى text (يزيل تحذير unsupported_reg_types ويسمح بـpg_upgrade).
-- (2) سحب SELECT من anon على أربعة جداول اجتماعية قديمة (friendships/messages/offers/deliveries): الواجهة تقرأها بجلسة authenticated فقط،
--     وسياسات RLS تعيد صفرًا لـanon أصلًا، فلا أثر وظيفي؛ دفاع متعدد الطبقات. لا تغيير على authenticated. لم يُطبَّق على أي بيئة بعد.
begin;
do $$ begin
  if exists (select 1 from pg_attribute a where a.attrelid='public.v2_b8_acl_backup'::regclass and a.attname='fn' and a.atttypid='regprocedure'::regtype) then
    alter table public.v2_b8_acl_backup alter column fn type text using fn::text;
  end if;
end $$;
revoke select on public.friendships, public.messages, public.offers, public.deliveries from anon;
commit;
