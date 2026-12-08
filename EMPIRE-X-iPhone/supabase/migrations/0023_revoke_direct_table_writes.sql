-- 0023: لا كتابة مباشرة على جداول public من الأدوار العامة (anon/authenticated).
-- الكتابة تتم حصريًا عبر دوال SECURITY DEFINER المحمية. آمن ومتكرر (idempotent) ولا يحذف بيانات.
-- Production: الحالة مطابقة مسبقًا (0 صلاحيات) ⇒ لا أثر. Staging: طُبّق 2026-12-07 (كان 84 صلاحية على 14 جدولًا، محمية بـRLS لكن مخالفة لمبدأ أقل صلاحية).
do $$declare t text; begin
 for t in select distinct table_name from information_schema.role_table_grants
   where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('INSERT','UPDATE','DELETE','TRUNCATE')
 loop execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t); end loop;
end$$;
-- منع إعادة المنح التلقائي للجداول الجديدة
alter default privileges in schema public revoke insert, update, delete, truncate on tables from anon, authenticated;
