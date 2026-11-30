-- EMPIRE X — إشعارات التسجيل على Production: ٥) التراجع — مُولَّد آليًا من rollback_0016.sql (sha256:2d180e288912)
-- المستوى 1 (فوري، يكفي غالبًا): select public.signup_notify_configure(null,false);
-- EMPIRE X — التراجع عن 0016 (إشعارات التسجيل). لا يمس auth.users ولا الحسابات ولا الأرصدة ولا التقدم.
-- المستوى 1 (فوري، لا يحذف شيئًا): إيقاف الإرسال فقط
--   select public.signup_notify_configure(null,false);
--
-- المستوى 2 (إزالة كاملة لعناصر الإشعارات فقط):
begin;
drop trigger if exists signup_notify_enqueue on auth.users;          -- مشغّل الإشعار فقط؛ on_auth_user_created يبقى كما هو
do $$ begin perform cron.unschedule('signup-notifications'); exception when others then null; end $$;
drop function if exists public.admin_signup_notify_status();
drop function if exists public.signup_notify_status();
drop function if exists public.signup_notify_configure(text,boolean,int);
drop function if exists public._signup_notify_tick();
drop function if exists public.signup_notify_is_admin(uuid);
drop function if exists public.signup_notify_log_test(boolean,text,int,text,text);
drop function if exists public.signup_notify_result(uuid,boolean,text,int,text,boolean);
drop function if exists public.signup_notify_claim(int);
drop function if exists public.signup_notify_auth(text);
drop function if exists public._signup_notify_enqueue();
drop function if exists public._sa_day_start();
drop function if exists public.signup_notify_total_accounts();
-- جداول الإشعارات فقط (تحتوي سجل الرسائل، لا بيانات لاعبين). احذف السطر التالي إن أردت الاحتفاظ بالسجل:
drop table if exists public.signup_notify_queue, public.notify_email_log, public.signup_notify_config;
do $$ begin delete from vault.secrets where name in ('signup_notify_cron_secret','signup_notify_gateway_key'); exception when others then null; end $$;
commit;
-- تحقق: select count(*) from pg_trigger where tgname='signup_notify_enqueue';  -- 0

select (select count(*) from pg_trigger where tgname='signup_notify_enqueue') notify_trigger_left, (select count(*) from pg_trigger where tgname='on_auth_user_created') profile_trigger, (select count(*) from auth.users) accounts;
