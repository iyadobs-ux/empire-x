with f as (
 select 'fn' k, p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' n,
  md5(p.prosrc||'|'||p.provolatile::text||'|'||p.prosecdef::text||'|'||coalesce(array_to_string(p.proconfig,','),'')||'|'||pg_get_function_result(p.oid)
   ||'|'||has_function_privilege('anon',p.oid,'execute')||has_function_privilege('authenticated',p.oid,'execute')) h
 from pg_proc p where p.pronamespace='public'::regnamespace
 union all select 'col', table_name||'.'||column_name, md5(data_type||'|'||coalesce(column_default,'')||'|'||is_nullable) from information_schema.columns where table_schema='public'
 union all select 'pol', tablename||'.'||policyname, md5(cmd||'|'||coalesce(qual,'')||'|'||coalesce(with_check,'')||'|'||array_to_string(roles,',')) from pg_policies where schemaname='public'
 union all select 'trg', c.relname||'.'||t.tgname, md5(pg_get_triggerdef(t.oid)) from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal and c.relnamespace in ('public'::regnamespace,'auth'::regnamespace)
 union all select 'con', conrelid::regclass::text||'.'||conname, md5(pg_get_constraintdef(oid)) from pg_constraint where connamespace='public'::regnamespace
 union all select 'idx', indexname, md5(indexdef) from pg_indexes where schemaname='public'
 union all select 'rls', relname, relrowsecurity::text from pg_class where relnamespace='public'::regnamespace and relkind='r'
 union all select 'tgrant', table_name||'.'||grantee, md5(string_agg(privilege_type,',' order by privilege_type)) from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') group by table_name, grantee
 union all select 'setting', key, md5(value::text) from public.game_settings
)
select k||chr(9)||n||chr(9)||h line from f order by 1;
