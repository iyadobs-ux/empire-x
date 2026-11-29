-- تدقيق أمني للقراءة فقط (لا يعدّل شيئًا). شغّله في Supabase SQL Editor على Staging ثم الإنتاج بعد الموافقة.
-- A) الدوال: SECURITY DEFINER بلا search_path ثابت، وصلاحيات التنفيذ
select p.oid::regprocedure::text as fn, p.prosecdef as secdef,
  coalesce((select option_value from pg_options_to_table(p.proconfig) where option_name='search_path'),'(غير مضبوط)') as search_path,
  has_function_privilege('anon',p.oid,'execute') as anon_exec,
  has_function_privilege('authenticated',p.oid,'execute') as auth_exec,
  has_function_privilege('public',p.oid,'execute') as public_exec
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
  and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e')
order by (coalesce((select option_value from pg_options_to_table(p.proconfig) where option_name='search_path'),'')='') desc, p.prosecdef desc, 1;
-- B) الجداول: RLS وعدد السياسات وصلاحيات الأدوار
select c.relname as tbl, c.relrowsecurity as rls,
  (select count(*) from pg_policy x where x.polrelid=c.oid) as policies,
  has_table_privilege('anon',c.oid,'select,insert,update,delete') as anon_any,
  has_table_privilege('authenticated',c.oid,'insert') as auth_insert,
  has_table_privilege('authenticated',c.oid,'update') as auth_update,
  has_table_privilege('authenticated',c.oid,'delete') as auth_delete,
  has_table_privilege('authenticated',c.oid,'select') as auth_select
from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' order by 1;
-- C) صفوف مشبوهة: أي دالة SECURITY DEFINER قابلة للتنفيذ من anon؟
select p.oid::regprocedure::text as anon_callable_secdef from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prosecdef and has_function_privilege('anon',p.oid,'execute');
-- D) نُسخ متعددة (overloads) للدوال الحساسة
select proname, count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and proname in ('trade_stock','save_state','quote_stock') group by 1;
