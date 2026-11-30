-- EMPIRE X — إشعارات التسجيل على Production: ٤) تحقق — قراءة فقط
select k, case when ok then 'PASS' else 'FAIL' end r, d from (
 select 1 o,'installed' k, to_regclass('public.signup_notify_queue') is not null ok, '' d
 union all select 2,'notify trigger on auth.users', exists(select 1 from pg_trigger where tgname='signup_notify_enqueue' and tgrelid='auth.users'::regclass), ''
 union all select 3,'profile trigger intact', exists(select 1 from pg_trigger where tgname='on_auth_user_created' and tgrelid='auth.users'::regclass), ''
 union all select 4,'cron job active', exists(select 1 from cron.job where jobname='signup-notifications' and active), ''
 union all select 5,'cron secret in vault', exists(select 1 from vault.secrets where name='signup_notify_cron_secret'), ''
 union all select 6,'gateway key in vault', exists(select 1 from vault.secrets where name='signup_notify_gateway_key'), 'بعد الخطوة ١ من 22'
 union all select 7,'not exposed to players', not exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and proname like '%signup_notify%' and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('authenticated',p.oid,'execute'))), ''
 union all select 8,'service_role grants', has_function_privilege('service_role','public.signup_notify_claim(integer)','execute') and has_function_privilege('service_role','public.signup_notify_total_accounts()','execute'), ''
 union all select 9,'no backfill of existing accounts', not exists(select 1 from public.signup_notify_queue q join auth.users u on u.id=q.user_id join public.signup_notify_config c on c.id where u.created_at<c.activated_at), ''
 union all select 10,'no duplicates', not exists(select user_id from public.notify_email_log where kind='signup' and ok group by user_id having count(*)>1), ''
 union all select 11,'daily cap', (select daily_cap from public.signup_notify_config where id)<=30, (select 'cap='||daily_cap||' sent_today='||(select count(*) from public.notify_email_log where ok and kind='signup' and at>=public._sa_day_start()) from public.signup_notify_config where id)
 union all select 12,'state', true, (select 'enabled='||enabled||' url='||coalesce(function_url,'null') from public.signup_notify_config where id)
) t order by o;
