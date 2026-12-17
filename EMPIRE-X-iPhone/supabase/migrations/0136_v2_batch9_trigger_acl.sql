-- 0136 (الدفعة 9): دوال المشغّلات (trigger) لا تُنفَّذ من الواجهة. لا تغيير في المنطق. لم يُطبَّق على أي بيئة خارجية.
do $$ declare r record; begin
  for r in select p.oid::regprocedure fn from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.prorettype='trigger'::regtype
  loop execute format('revoke execute on function %s from public, anon, authenticated', r.fn); end loop;
end $$;
