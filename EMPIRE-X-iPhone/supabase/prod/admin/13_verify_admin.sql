-- EMPIRE X — لوحة الإدارة الرسمية: ٤) التحقق بعد الترقية — قراءة فقط. كل البنود يجب أن تكون PASS.
with c as (select
  (select count(*) from auth.users) users, (select count(*) from public.profiles) profiles,
  (select count(*) from auth.users where email_confirmed_at is not null) confirmed,
  (select count(distinct user_id) from public.server_players) joined,
  (select count(*) from auth.users where created_at>=(date_trunc('day',now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh')) today)
select k, case when ok then 'PASS' else 'FAIL' end r, d from (
 select 1 o,'admin tables' k, to_regclass('public.admin_members') is not null and to_regclass('public.admin_live_signals') is not null and to_regclass('public.admin_audit') is not null ok, '' d
 union all select 2,'account counters = raw counts', (select (public._account_counts()->>'total')::bigint=users and (public._account_counts()->>'confirmed')::bigint=confirmed and (public._account_counts()->>'joined')::bigint=joined and (public._account_counts()->>'new_today')::bigint=today from c),
   (select format('accounts=%s confirmed=%s joined=%s today_riyadh=%s', users, confirmed, joined, today) from c)
 union all select 3,'profiles = auth.users', (select profiles=users from c), (select format('%s / %s', profiles, users) from c)
 union all select 4,'heartbeat(uuid,text) + old call', to_regprocedure('public.heartbeat(uuid,text)') is not null and not exists(select 1 from pg_proc where proname='heartbeat' and pronamespace='public'::regnamespace and pronargs=0), ''
 union all select 5,'live triggers', (select count(*) from pg_trigger where tgname='live_bump')=17 and exists(select 1 from pg_trigger where tgname='track_activity'), (select count(*)::text from pg_trigger where tgname='live_bump')
 union all select 6,'auth confirm trigger', exists(select 1 from pg_trigger where tgname='admin_live_auth_confirm' and tgrelid='auth.users'::regclass), ''
 union all select 7,'realtime: admin_live_signals', exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and tablename='admin_live_signals') and has_table_privilege('authenticated','public.admin_live_signals','select'), ''
 union all select 8,'RLS on all tables', not exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity), ''
 union all select 9,'no anon-executable functions (except game_status)', not exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and has_function_privilege('anon',p.oid,'execute') and proname<>'game_status'), ''
 union all select 10,'internal functions hidden', not has_function_privilege('authenticated','public._account_counts()','execute') and not has_function_privilege('authenticated','public.admin_bootstrap_owner(text)','execute') and not has_function_privilege('authenticated','public._live_signal(text)','execute'), ''
 union all select 11,'safe search_path on all functions', not exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp')), ''
 union all select 12,'admin functions VOLATILE', not exists(select 1 from pg_proc where pronamespace='public'::regnamespace and proname like 'admin\_%' and provolatile<>'v' and proname not in ('admin_has','admin_guard')), ''
 union all select 13,'no TRUNCATE/TRIGGER for public roles', not exists(select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('TRUNCATE','TRIGGER','REFERENCES','MAINTAIN')), ''
 union all select 14,'MFA required setting', coalesce((select value::text from public.game_settings where key='admin_require_mfa'),'') in ('1','"1"'), ''
 union all select 15,'econ enforcement off', coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'0') in ('0','"0"'), ''
 union all select 16,'admin team (0 before bootstrap, 1 owner after)', (select count(*) from public.admin_members)<=1, (select count(*)::text||' member(s), owners='||count(*) filter (where role='super_admin') from public.admin_members)
 union all select 17,'0016 notifications not installed', to_regclass('public.signup_notify_queue') is null, 'قرار منفصل'
) t order by o;
