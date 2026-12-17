-- تراجع 0136: إعادة منح التنفيذ لـ authenticated على دوال المشغّلات كما بعد 0135
do $$ declare r record; begin
  for r in select p.oid::regprocedure fn from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.prorettype='trigger'::regtype
  loop execute format('grant execute on function %s to authenticated, service_role', r.fn); end loop;
end $$;
