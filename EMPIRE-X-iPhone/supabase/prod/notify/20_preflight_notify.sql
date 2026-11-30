-- EMPIRE X — إشعارات التسجيل على Production: ١) فحص مسبق — قراءة فقط
select k, v, expect from (values
 (1,'0009 present', (to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is not null)::text, 'true'),
 (2,'0016 present', (to_regclass('public.signup_notify_queue') is not null)::text, 'false'),
 (3,'extensions', (select string_agg(extname,',' order by extname) from pg_extension where extname in ('pg_cron','pg_net','supabase_vault')), 'pg_cron,pg_net,supabase_vault'),
 (4,'auth.users triggers', (select string_agg(tgname,',' order by tgname) from pg_trigger where tgrelid='auth.users'::regclass and not tgisinternal), 'on_auth_user_created (+admin_live_auth_confirm إن طُبقت لوحة الإدارة)'),
 (5,'cron jobs', (select count(*) from cron.job)::text, '0'),
 (6,'vault notify secrets', (select count(*) from vault.secrets where name like 'signup_notify%')::text, '0'),
 (7,'accounts', (select count(*) from auth.users)::text, 'العدد الحالي — لن يُرسل عنهم أي إشعار (التفعيل للتسجيلات الجديدة فقط)'),
 (8,'admin panel installed', (to_regprocedure('public._admin_require(text)') is not null)::text, 'true إن طُبقت لوحة الإدارة أولًا (يُنشئ admin_signup_notify_status)')
) t(o,k,v,expect) order by o;
