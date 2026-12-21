-- rollback_0147: يعيد الدالتين إلى حالتهما (بلا search_path مثبّت).
begin;
do $$ declare r record; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('v2_guard_flow_ro','v2_guard_ref') loop
    execute format('alter function %s reset search_path', r.f); end loop; end $$;
commit;
