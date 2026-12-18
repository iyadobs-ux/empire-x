-- تراجع 0139: إعادة SELECT لـanon على الجداول الأربعة (كما كانت). تحويل العمود إلى regprocedure اختياري (كل الدوال المسجلة ما زالت موجودة).
begin;
grant select on public.friendships, public.messages, public.offers, public.deliveries to anon;
do $$ begin
  if exists (select 1 from pg_attribute a where a.attrelid='public.v2_b8_acl_backup'::regclass and a.attname='fn' and a.atttypid='text'::regtype) then
    begin alter table public.v2_b8_acl_backup alter column fn type regprocedure using fn::regprocedure;
    exception when others then raise notice 'regprocedure revert skipped: %', sqlerrm; end;
  end if;
end $$;
commit;
