-- 0147_v2_guard_search_path_DRAFT — مسودة (غير مطبّقة). لا تُطبَّق دون موافقة المالك. معاملة واحدة، idempotent.
-- يثبّت search_path للدالتين v2_guard_flow_ro وv2_guard_ref (تحذير Supabase function_search_path_mutable). لا تغيير في المنطق ولا الصلاحيات ولا البيانات.
begin;
do $$ declare r record; n int := 0; begin
  for r in select p.oid::regprocedure f from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('v2_guard_flow_ro','v2_guard_ref') loop
    execute format('alter function %s set search_path = public, pg_temp', r.f); n := n + 1; end loop;
  if n <> 2 then raise exception '0147: توقّعت دالتين فوجدت %', n; end if;
  if exists (select 1 from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('v2_guard_flow_ro','v2_guard_ref') and (p.proconfig is null or not p.proconfig::text like '%search_path%')) then raise exception '0147: search_path لم يُثبَّت'; end if;
end $$;
commit;
