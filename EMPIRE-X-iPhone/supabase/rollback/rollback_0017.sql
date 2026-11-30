-- EMPIRE X — تراجع عن 0017 (عدادات الحسابات) — لا يحذف أي جدول أو صف
begin;
drop trigger if exists admin_live_auth_confirm on auth.users;   -- المشغّل الوحيد الذي أضافه 0017 على auth.users
revoke execute on function public.admin_live_stats() from authenticated;
commit;
-- تحقق (يجب أن يرجع 0): select count(*) from pg_trigger where tgname='admin_live_auth_confirm';
