-- ١) فحص ما قبل الترقية — للقراءة فقط، لا يغيّر شيئًا. شغّله على Production وأرسل النتيجة.
select 'postgres' k, current_setting('server_version') v
union all select 'auth.users', count(*)::text from auth.users
union all select 'profiles', count(*)::text from public.profiles
union all select 'server_players', count(*)::text from public.server_players
union all select 'servers', count(*)::text from public.servers
union all select 'servers over 174', count(*)::text from public.servers where max_players>174
union all select '0004 (save_state rejected)', (pg_get_functiondef('public.save_state(uuid,jsonb,integer,numeric)'::regprocedure) like '%''rejected'',true%')::text
union all select '0005 (capacity check 1..174)', (exists(select 1 from pg_constraint where conname='servers_max_players_check' and pg_get_constraintdef(oid) like '%174%'))::text
union all select 'servers capacity < 1', count(*)::text from public.servers where max_players<1
union all select '0006 (econ_ledger)', (to_regclass('public.econ_ledger') is not null)::text
union all select '0007 (quote_stock)', (to_regprocedure('public.quote_stock(uuid,text,integer,text)') is not null)::text
union all select '0009 (_trade_stock_core)', (to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is not null)::text
union all select 'econ_enforce_shares', coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'(غير موجود)');
-- المتوقع الآن: 0004=true، والبقية false (إن كانت 0005 true فلا مشكلة: الملف آمن للتكرار).
