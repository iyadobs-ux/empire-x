#!/usr/bin/env python3
"""يولّد حزمة تفعيل إشعارات التسجيل على Production من 0016 نفسه (ما اختُبر = ما يُنفّذ).
الناتج: supabase/prod/notify/21_install_notify_0016.sql و 24_rollback_notify.sql  (--check للتحقق)"""
import pathlib, re, sys, hashlib
R = pathlib.Path(__file__).resolve().parent.parent / 'supabase'
mig = (R / 'migrations' / '0016_signup_notifications.sql').read_text(encoding='utf-8')
rb = (R / 'rollback' / 'rollback_0016.sql').read_text(encoding='utf-8')
h = lambda t: hashlib.sha256(t.encode()).hexdigest()[:12]
if re.search(r'(?im)^\s*(begin|commit)\s*;', mig): raise SystemExit('0016 contains begin/commit')
INSTALL = """-- EMPIRE X — إشعارات التسجيل على Production: ٢) التثبيت (معطّل) — مُولَّد آليًا من 0016 (sha256:%s). لا تعدّله يدويًا.
-- معاملة واحدة. لا يرسل أي بريد: النظام يُثبَّت بحالة enabled=false حتى خطوة التفعيل (22).
-- لا يمس الحسابات أو الملفات أو الحفظ أو الأرصدة. المشغّل الجديد على auth.users لا يمكن أن يُفشل التسجيل (يتجاهل أي خطأ).
begin;
set local lock_timeout = '10s';
set local statement_timeout = '2min';
create temp table _nt_pre on commit drop as
  select 'auth.users'::text t, count(*) n, md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) h from auth.users
  union all select 'profiles', count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text,',' order by id),'')) from public.profiles
  union all select 'server_players', count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text,',' order by id),'')) from public.server_players;
do $$ begin
  if to_regprocedure('public._trade_stock_core(uuid,text,text,integer,text,integer,numeric)') is null then raise exception 'PRECHECK: 0009 غير مطبقة — توقف'; end if;
  if not exists(select 1 from pg_extension where extname='pg_net') or not exists(select 1 from pg_extension where extname='pg_cron') then raise exception 'PRECHECK: pg_net/pg_cron غير مفعّلة'; end if;
end $$;
-- ======================== 0016_signup_notifications.sql ========================
%s
-- ======================== تحقق نهائي داخل المعاملة
do $$ declare x record; c bigint; hh text; begin
  for x in select * from _nt_pre loop
    execute case x.t
      when 'auth.users' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(email,'')||coalesce(email_confirmed_at::text,''),',' order by id),'')) from auth.users$q$
      when 'profiles' then $q$select count(*), md5(coalesce(string_agg(id::text||coalesce(display_name,'')||banned::text||is_admin::text,',' order by id),'')) from public.profiles$q$
      else $q$select count(*), md5(coalesce(string_agg(id::text||md5(coalesce(state::text,''))||diamonds::text,',' order by id),'')) from public.server_players$q$ end into c, hh;
    if c<>x.n or hh<>x.h then raise exception 'POSTCHECK: تغيّرت بيانات %% — أُلغي التثبيت', x.t; end if; end loop;
  if (select enabled from public.signup_notify_config where id) then raise exception 'POSTCHECK: النظام مفعّل (يجب أن يُثبَّت معطّلًا)'; end if;
  if not exists(select 1 from pg_trigger where tgname='signup_notify_enqueue' and tgrelid='auth.users'::regclass) then raise exception 'POSTCHECK: مشغّل الإشعار غير موجود'; end if;
  if not exists(select 1 from pg_trigger where tgname='on_auth_user_created' and tgrelid='auth.users'::regclass) then raise exception 'POSTCHECK: مشغّل إنشاء الملف الأصلي مفقود'; end if;
  if exists(select 1 from pg_proc p where pronamespace='public'::regnamespace and (proname like 'signup_notify%%' or proname like '_signup_notify%%') and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('authenticated',p.oid,'execute')))
    then raise exception 'POSTCHECK: دالة إشعار مكشوفة للاعبين/الزوار'; end if;
  if not has_function_privilege('service_role','public.signup_notify_claim(integer)','execute') or not has_function_privilege('service_role','public.signup_notify_result(uuid,boolean,text,integer,text,boolean)','execute')
     or not has_function_privilege('service_role','public.signup_notify_auth(text)','execute') or not has_function_privilege('service_role','public.signup_notify_total_accounts()','execute')
    then raise exception 'POSTCHECK: صلاحيات service_role ناقصة (صلاحيات Production الافتراضية لا تمنحها تلقائيًا)'; end if;
  if exists(select 1 from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity) then raise exception 'POSTCHECK: جدول بلا RLS'; end if;
  if exists(select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and table_name in ('signup_notify_config','signup_notify_queue','notify_email_log'))
    then raise exception 'POSTCHECK: جداول الإشعار مكشوفة'; end if;
  raise notice 'EMPIRE X: تثبيت الإشعارات (معطّل) نجح';
end $$;
commit;
select 'NOTIFY INSTALL OK (disabled)' as result, (select count(*) from auth.users) accounts, (select enabled from public.signup_notify_config where id) enabled;
""" % (h(mig), mig)
ROLLBACK = """-- EMPIRE X — إشعارات التسجيل على Production: ٥) التراجع — مُولَّد آليًا من rollback_0016.sql (sha256:%s)
-- المستوى 1 (فوري، يكفي غالبًا): select public.signup_notify_configure(null,false);
%s
select (select count(*) from pg_trigger where tgname='signup_notify_enqueue') notify_trigger_left, (select count(*) from pg_trigger where tgname='on_auth_user_created') profile_trigger, (select count(*) from auth.users) accounts;
""" % (h(rb), rb)
files = {R/'prod'/'notify'/'21_install_notify_0016.sql': INSTALL, R/'prod'/'notify'/'24_rollback_notify.sql': ROLLBACK}
if '--check' in sys.argv:
    bad=[p.name for p,c in files.items() if not p.exists() or p.read_text(encoding='utf-8')!=c]; print('OUTDATED '+','.join(bad) if bad else 'notify package up to date'); sys.exit(1 if bad else 0)
for p,c in files.items(): p.write_text(c,encoding='utf-8'); print('written',p.name,len(c))
