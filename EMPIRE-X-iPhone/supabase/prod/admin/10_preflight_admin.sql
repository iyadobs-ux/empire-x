-- EMPIRE X — لوحة الإدارة الرسمية: ١) فحص ما قبل الترقية — قراءة فقط، لا يغيّر شيئًا.
-- شغّله على Production وأرسل النتيجة. المتوقع موضّح في العمود expect.
select k, v, expect from (values
 (1,'postgres', current_setting('server_version'), '15+ / 17'),
 (2,'auth.users', (select count(*) from auth.users)::text, 'العدد الحالي (سيُقارن بعد الترقية)'),
 (3,'confirmed', (select count(*) from auth.users where email_confirmed_at is not null)::text, '—'),
 (4,'profiles', (select count(*) from public.profiles)::text, '= auth.users'),
 (5,'joined (distinct)', (select count(distinct user_id) from public.server_players)::text, '—'),
 (6,'new today (Riyadh)', (select count(*) from auth.users where created_at>=(date_trunc('day',now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh'))::text, '—'),
 (7,'0009 present (_trade_stock_core)', (to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is not null)::text, 'true'),
 (8,'0010 present (admin_members)', (to_regclass('public.admin_members') is not null)::text, 'false (أو true عند إعادة التشغيل)'),
 (9,'0015 present (admin_live_signals)', (to_regclass('public.admin_live_signals') is not null)::text, 'false'),
 (10,'0016 present (signup_notify_queue)', (to_regclass('public.signup_notify_queue') is not null)::text, 'false — الإشعارات خارج هذه الترقية'),
 (11,'heartbeat signature', (select string_agg(pg_get_function_identity_arguments(oid),'|') from pg_proc where proname='heartbeat' and pronamespace='public'::regnamespace), '(فارغ) = بلا معاملات'),
 (12,'legacy is_admin accounts', (select count(*) from public.profiles where is_admin)::text, '0'),
 (13,'econ_enforce_shares', coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'(none)'), '0'),
 (14,'tables without RLS', (select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity)::text, '0'),
 (15,'realtime publication', (select string_agg(tablename,',' order by tablename) from pg_publication_tables where pubname='supabase_realtime'), 'deliveries,friendships,messages,offers,server_feed'),
 (16,'auth.users triggers', (select string_agg(tgname,',' order by tgname) from pg_trigger where tgrelid='auth.users'::regclass and not tgisinternal), 'on_auth_user_created'),
 (17,'servers', (select count(*) from public.servers)::text, '—')
) t(o,k,v,expect) order by o;
