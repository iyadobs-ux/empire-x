#!/usr/bin/env python3
"""يولّد حزمة ترقية Production للوحة الإدارة من ملفات الهجرة نفسها (حتى لا يختلف ما اختُبر عمّا يُنفّذ).
الناتج: supabase/prod/admin/11_upgrade_admin_0010_0019.sql و 14_rollback_admin.sql
تشغيل: python3 tools/build_prod_admin.py  (ثم --check في الاختبارات للتأكد أن الملفات محدّثة)"""
import pathlib, re, sys, hashlib
R = pathlib.Path(__file__).resolve().parent.parent / 'supabase'
MIG = ['0010_admin_rbac', '0011_admin_ops', '0012_live_content', '0013_admin_business', '0014_admin_fixes', '0015_admin_live', '0017_admin_account_counts', '0018_admin_finance_gating', '0019_flags_missions_errors']
RB = ['rollback_0019', 'rollback_0018', 'rollback_0017', 'rollback_0014_0015', 'rollback_0010_0013']

def strip_tx(sql):  # ملفات التراجع تحوي begin/commit خاصة بها: نزيلها لنجمعها في معاملة واحدة
    return re.sub(r'(?im)^\s*(begin|commit)\s*;\s*$', '', sql)

def body(names, folder, tx):
    out = []
    for n in names:
        t = (R / folder / (n + '.sql')).read_text(encoding='utf-8')
        if re.search(r'(?im)^\s*(begin|commit)\s*;', t) and not tx:
            raise SystemExit('ERROR: %s يحوي begin/commit' % n)
        h = hashlib.sha256(t.encode()).hexdigest()[:12]
        out.append('\n-- ======================== %s.sql (sha256:%s) ========================\n' % (n, h) + (strip_tx(t) if tx else t))
    return ''.join(out)

PRE = r"""-- EMPIRE X — لوحة الإدارة الرسمية: ٢) ترقية Production من 0009 إلى لوحة الإدارة (0010–0015 + 0017–0019)
-- مُولَّد آليًا بواسطة tools/build_prod_admin.py — لا تعدّله يدويًا.
-- معاملة واحدة: إمّا تنجح كلها أو لا يتغير شيء. لا يحذف جدولًا ولا صفًا ولا حسابًا. الإنفاذ الاقتصادي يبقى 0.
-- لا يتضمن 0016 (إشعارات التسجيل) — قرار منفصل بعد اختبارها على Staging.
-- قبل التشغيل: نسخة احتياطية ناجحة + نتيجة 10_preflight_admin.sql مطابقة للمتوقع.
begin;
set local lock_timeout = '10s';
set local statement_timeout = '5min';
-- لقطة قبل الترقية (للتحقق النهائي داخل المعاملة)
create temp table _adm_pre on commit drop as
  select 'auth.users'::text t, count(*) n, md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) h from auth.users
  union all select 'profiles', count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text||coalesce(public_id,''),',' order by id),'')) from public.profiles
  union all select 'server_players', count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text||state_version::text,',' order by id),'')) from public.server_players
  union all select 'servers', count(*), md5(coalesce(string_agg(id::text||name||max_players::text,',' order by id),'')) from public.servers
  union all select 'messages', count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.messages
  union all select 'purchases', count(*), md5(coalesce(string_agg(id::text||status,',' order by id),'')) from public.purchases
  union all select 'econ_ledger', count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.econ_ledger;
do $$ begin
  if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null
  then raise exception 'PRECHECK: 0009 غير مطبقة على هذه القاعدة — توقف (لم يتغير شيء)'; end if;
  if to_regclass('public.signup_notify_queue') is not null then raise notice 'ملاحظة: 0016 موجودة مسبقًا ولن تُمس'; end if;
end $$;
-- عدد أعضاء الإدارة قبل الترقية (0 في التشغيل الأول؛ عند إعادة التشغيل بعد تراجع يبقى كما هو)
do $$ declare n bigint:=0; begin
  if to_regclass('public.admin_members') is not null then execute 'select count(*) from public.admin_members' into n; end if;
  perform set_config('empirex.adm_pre', n::text, true); end $$;
"""

POST = r"""

-- ======================== تحصين إضافي (آمن): سحب TRUNCATE/TRIGGER/REFERENCES/MAINTAIN من الأدوار العامة
-- (منحتها إعدادات Supabase الافتراضية لبعض الجداول؛ لا تستخدمها اللعبة ولا تمر عبر RLS)
do $$ declare r record; pv text:=case when current_setting('server_version_num')::int>=170000 then 'truncate, trigger, references, maintain' else 'truncate, trigger, references' end; begin
  for r in select c.relname from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' loop
    execute format('revoke %s on public.%I from anon, authenticated', pv, r.relname);
  end loop; end $$;

-- ======================== تحقق نهائي داخل المعاملة: أي فشل يلغي الترقية كلها
do $$ declare x record; h text; c bigint; begin
  for x in select * from _adm_pre loop
    execute case x.t
      when 'auth.users' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) from auth.users$q$
      when 'profiles' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text||coalesce(public_id,''),',' order by id),'')) from public.profiles$q$
      when 'server_players' then $q$select count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text||state_version::text,',' order by id),'')) from public.server_players$q$
      when 'servers' then $q$select count(*), md5(coalesce(string_agg(id::text||name||max_players::text,',' order by id),'')) from public.servers$q$
      when 'messages' then $q$select count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.messages$q$
      when 'purchases' then $q$select count(*), md5(coalesce(string_agg(id::text||status,',' order by id),'')) from public.purchases$q$
      else $q$select count(*), md5(coalesce(string_agg(id::text,',' order by id),'')) from public.econ_ledger$q$ end into c, h;
    if c<>x.n or h<>x.h then raise exception 'POSTCHECK: تغيّرت بيانات % (% → %) — أُلغيت الترقية', x.t, x.n, c; end if;
  end loop;
  if coalesce((select value::text from public.game_settings where key='econ_enforce_shares'),'0') not in ('0','"0"') then raise exception 'POSTCHECK: الإنفاذ ليس 0'; end if;
  if (select count(*) from public.admin_members) > current_setting('empirex.adm_pre')::bigint then raise exception 'POSTCHECK: أُضيف أعضاء إدارة أثناء الترقية (يجب ألا يُنقل أي حساب)'; end if;
  if to_regprocedure('public.admin_live_stats()') is null or to_regprocedure('public.admin_session()') is null or to_regprocedure('public._account_counts()') is null
     or to_regclass('public.admin_live_signals') is null then raise exception 'POSTCHECK: دوال/جداول ناقصة'; end if;
  if to_regprocedure('public.heartbeat(uuid,text)') is null then raise exception 'POSTCHECK: heartbeat الجديدة غير موجودة'; end if;
  if position('_admin_analytics_core' in (select prosrc from pg_proc where oid='public.admin_analytics(integer)'::regprocedure))=0
     or position('_admin_players_search_core' in (select prosrc from pg_proc where oid='public.admin_players_search(jsonb)'::regprocedure))=0
     or position('_admin_player_core' in (select prosrc from pg_proc where oid='public.admin_player(uuid)'::regprocedure))=0
     or has_function_privilege('authenticated','public._admin_analytics_core(integer)','execute') or has_function_privilege('authenticated','public._admin_players_search_core(jsonb)','execute') or has_function_privilege('authenticated','public._admin_player_core(uuid)','execute')
  then raise exception 'POSTCHECK: حجب المالية (0018) غير مركّب'; end if;
  if not exists(select 1 from pg_trigger where tgname='registration_gate' and tgrelid='auth.users'::regclass) or not exists(select 1 from pg_trigger where tgname='mission_daily_guard')
     or position('_load_state_core' in (select prosrc from pg_proc where oid='public.load_state(uuid)'::regprocedure))=0
     or not has_function_privilege('authenticated','public.load_state(uuid)','execute') or has_function_privilege('authenticated','public._load_state_core(uuid)','execute')
  then raise exception 'POSTCHECK: 0019 غير مركّب'; end if;
  if has_function_privilege('anon','public.admin_live_stats()','execute') or has_function_privilege('authenticated','public._account_counts()','execute')
     or has_function_privilege('authenticated','public.admin_bootstrap_owner(text)','execute') or has_function_privilege('authenticated','public._live_signal(text)','execute')
  then raise exception 'POSTCHECK: دالة داخلية مكشوفة'; end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and has_function_privilege('anon',p.oid,'execute')
            and p.proname not in ('game_status')) then raise exception 'POSTCHECK: دالة قابلة للتنفيذ للزوار: %', (select string_agg(proname,',') from pg_proc p where pronamespace='public'::regnamespace and has_function_privilege('anon',p.oid,'execute')); end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp'))
  then raise exception 'POSTCHECK: دالة بلا search_path آمن: %', (select string_agg(proname,',') from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and not exists(select 1 from pg_options_to_table(p.proconfig) o where o.option_name='search_path' and o.option_value like '%pg_temp')); end if;
  if exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) then raise exception 'POSTCHECK: جدول بلا RLS'; end if;
  if exists(select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('TRUNCATE','TRIGGER','REFERENCES','MAINTAIN'))
  then raise exception 'POSTCHECK: صلاحيات TRUNCATE/TRIGGER باقية'; end if;
  raise notice 'EMPIRE X: ترقية لوحة الإدارة نجحت والتحقق سليم';
end $$;
commit;
select 'ADMIN UPGRADE OK' as result, (select count(*) from auth.users) accounts, (select count(distinct user_id) from public.server_players) joined,
  (select count(*) from public.admin_members) admin_members, (select value::text from public.game_settings where key='econ_enforce_shares') econ_enforce_shares;
"""

RBPRE = """-- EMPIRE X — لوحة الإدارة الرسمية: ٥) التراجع الكامل (0017 ثم 0014–0015 ثم 0010–0013) — معاملة واحدة
-- مُولَّد آليًا بواسطة tools/build_prod_admin.py. لا يحذف أي جدول أو صف أو عمود أو حساب.
-- الأثر: تتوقف لوحة الإدارة الجديدة، وتعود اللعبة لما كانت عليه (heartbeat() القديمة تبقى تعمل).
begin;
set local lock_timeout = '10s';
"""
RBPOST = """
commit;
select 'ADMIN ROLLBACK OK' as result, (select count(*) from auth.users) accounts, (select count(*) from public.server_players) players,
  (select count(*) from pg_trigger where tgname in ('live_bump','track_activity','admin_live_auth_confirm','join_gate','registration_gate','mission_daily_guard')) remaining_triggers;
"""

files = {
    R / 'prod' / 'admin' / '11_upgrade_admin_0010_0019.sql': PRE + body(MIG, 'migrations', False) + POST,
    R / 'prod' / 'admin' / '14_rollback_admin.sql': RBPRE + body(RB, 'rollback', True) + RBPOST,
}
if '--check' in sys.argv:
    bad = [str(p) for p, c in files.items() if not p.exists() or p.read_text(encoding='utf-8') != c]
    print('OUTDATED: ' + ', '.join(bad) if bad else 'prod admin package up to date'); sys.exit(1 if bad else 0)
for p, c in files.items():
    p.write_text(c, encoding='utf-8'); print('written', p.name, len(c), 'bytes')
