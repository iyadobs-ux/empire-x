-- EMPIRE X — تراجع عن 0018 (حجب المالية): يعيد الدوال الأصلية كما كانت. لا يحذف بيانات.
begin;
do $$ declare f record; begin
  for f in select * from (values ('admin_analytics','integer'),('admin_players_search','jsonb'),('admin_player','uuid')) v(n,a) loop
    if to_regprocedure(format('public.%I(%s)','_'||f.n||'_core',f.a)) is not null then
      execute format('drop function if exists public.%I(%s)',f.n,f.a);
      execute format('alter function public.%I(%s) rename to %I','_'||f.n||'_core',f.a,f.n);
      execute format('revoke execute on function public.%I(%s) from public, anon',f.n,f.a);
      execute format('grant execute on function public.%I(%s) to authenticated',f.n,f.a);
    end if; end loop; end $$;
drop function if exists public._admin_wrap_core(text,text);
commit;
