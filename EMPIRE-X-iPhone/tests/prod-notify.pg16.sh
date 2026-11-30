#!/usr/bin/env bash
# اختبار حزمة إشعارات التسجيل لـProduction على نسخة طبق الأصل من مخطط Production وصلاحياته (بلا بيانات حقيقية).
# pg_cron/pg_net/Vault غير متوفرة محليًا: تُحاكى بمخططات بسيطة (vault.secrets/decrypted_secrets، net.http_post يسجّل الطلبات).
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}
PK=supabase/prod/notify; AK=supabase/prod/admin
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
python3 tools/build_prod_notify.py --check >/dev/null; ok $? 0 "الحزمة مولّدة من 0016 الحالي"
mkdb(){ DB=$1; dropdb --if-exists $DB 2>/dev/null; createdb $DB
 psql -X -q -v ON_ERROR_STOP=1 -d $DB >/dev/null 2>&1 <<'SQL'
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,email_confirmed_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
create schema vault; create table vault.secrets(id uuid primary key default gen_random_uuid(),name text unique,secret text,description text);
create view vault.decrypted_secrets as select id,name,secret decrypted_secret from vault.secrets;
create function vault.create_secret(s text,n text,d text default null) returns uuid language sql as $$ insert into vault.secrets(name,secret,description) values(n,s,d) returning id $$;
create schema cron; create table cron.job(jobid serial,jobname text,schedule text,command text,active boolean default true);
create schema net; create table net.calls(id serial,url text,body jsonb,headers jsonb);
create function net.http_post(url text,body jsonb default '{}',params jsonb default '{}',headers jsonb default '{}',timeout_milliseconds int default 5000) returns bigint language sql as $$ insert into net.calls(url,body,headers) values(url,body,headers) returning id $$;
SQL
 psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/prod/_baseline_production_0001_0004.sql >/dev/null 2>&1 && psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/prod/02_upgrade_0005_0009.sql >/dev/null 2>&1 && psql -X -q -v ON_ERROR_STOP=1 -d $DB -f tests/prod-replica.sql >/dev/null 2>&1
 psql -X -q -d $DB -c "insert into auth.users(email,email_confirmed_at,created_at) select 'old'||i||'@example.test',now(),now()-interval '3 days' from generate_series(1,8) i" >/dev/null; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
INST(){ sed "s/if not exists(select 1 from pg_extension where extname='pg_net') or not exists(select 1 from pg_extension where extname='pg_cron') then/if false then/" $PK/21_install_notify_0016.sql | PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB 2>&1; }
SNAP="select md5(string_agg(x,'|')) from (select string_agg(id::text||email||coalesce(email_confirmed_at::text,''),',' order by id) x from auth.users union all select string_agg(id::text||display_name,',' order by id) from public.profiles union all select coalesce(string_agg(id::text||md5(state::text),',' order by id),'') from public.server_players) t"

# ===== أ) الإشعارات وحدها على قاعدة Production الحالية
mkdb prodnt
ok "$(psql -X -qtA -F'|' -d $DB -f $PK/20_preflight_notify.sql | awk -F'|' '$1=="0016 present"{print $2}')" false "الفحص المسبق: 0016 غير موجودة"
S0=$(V "$SNAP")
sed 's/^commit;$/select 1\/0;\ncommit;/' $PK/21_install_notify_0016.sql | sed "s/if not exists(select 1 from pg_extension where extname='pg_net') or not exists(select 1 from pg_extension where extname='pg_cron') then/if false then/" | psql -X -q -v ON_ERROR_STOP=1 -d $DB >/dev/null 2>&1
ok "$(V "select to_regclass('public.signup_notify_queue') is null and not exists(select 1 from pg_trigger where tgname='signup_notify_enqueue')")" t "تثبيت معطوب عمدًا: لا تغيير جزئي"
OUT=$(INST); ok "$(echo "$OUT" | grep -c 'NOTIFY INSTALL OK')" 1 "التثبيت نجح ${OUT:0:200}"
ok "$(V "$SNAP")" "$S0" "الحسابات والملفات والحفظ دون أي تغيير"
OUT=$(INST); ok "$(echo "$OUT" | grep -c 'NOTIFY INSTALL OK')" 1 "إعادة التثبيت آمنة"
ok "$(V "select count(*) from vault.secrets where name='signup_notify_cron_secret'")" 1 "سر الجدولة أُنشئ داخل Vault (مرة واحدة)"
ok "$(V "select has_table_privilege('service_role','public.profiles','select')")" f "(كما في Production: service_role لا يقرأ profiles مباشرة)"
ok "$(V "set role service_role; select public.signup_notify_total_accounts()")" 8 "عدد الحسابات لرسالة الاختبار يعمل لـservice_role رغم ذلك"
psql -X -q -d $DB -c "insert into auth.users(email,raw_user_meta_data) values('pre@example.test','{\"name\":\"قبل التفعيل\"}')" >/dev/null
ok "$(V "select count(*) from public.signup_notify_queue")" 0 "قبل التفعيل: التسجيل لا يُنشئ إشعارًا"
ok "$(V "select count(*) from public.profiles where id=(select id from auth.users where email='pre@example.test')")" 1 "التسجيل وإنشاء الملف يعملان مع المشغّل الجديد"
r=$(psql -X -qtA -d $DB -c "set role authenticated" -c "select public.signup_notify_status()" 2>&1); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" denied "لاعب لا يرى حالة الإشعارات";; esac
r=$(psql -X -qtA -d $DB -c "set role anon" -c "select count(*) from public.notify_email_log" 2>&1); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" denied "الزائر لا يقرأ سجل الرسائل";; esac
r=$(psql -X -qtA -d $DB -c "set role authenticated" -c "select public.signup_notify_configure(null,true)" 2>&1); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" denied "لاعب لا يفعّل الإشعارات";; esac
# التفعيل (22): مفتاح البوابة + الإعداد
psql -X -q -d $DB -c "select vault.create_secret('test-anon-jwt','signup_notify_gateway_key','t')" >/dev/null
V "select public.signup_notify_configure('https://rjkytwrgtxrnpwkalfyv.supabase.co/functions/v1/signup-notifications', true)" >/dev/null
r=$(psql -X -qtA -d $DB -c "select public.signup_notify_configure('https://evil.example.com/x', true)" 2>&1); case "$r" in *BAD_URL*) ok 1 1 x;; *) ok "$r" BAD_URL "رابط وظيفة غير موثوق مرفوض";; esac
ok "$(V "select public._signup_notify_tick()")" idle "لا إرسال عن الحسابات الحالية (9 حسابات قديمة)"
psql -X -q -d $DB -c "insert into auth.users(email,raw_user_meta_data,raw_app_meta_data) values('new@example.test','{\"name\":\"لاعب جديد\"}','{\"provider\":\"google\"}')" >/dev/null
ok "$(V "select count(*)||'/'||max(provider) from public.signup_notify_queue")" "1/google" "تسجيل جديد ← إشعار واحد في الطابور"
ok "$(V "select public._signup_notify_tick()")" called "الجدولة تستدعي الوظيفة"
ok "$(V "select (headers->>'x-cron-secret' is not null and headers->>'Authorization'='Bearer test-anon-jwt')::text||'/'||(body->>'mode') from net.calls order by id desc limit 1")" "true/cron" "الطلب يحمل سر الجدولة ومفتاح البوابة من Vault"
C=$(V "set role service_role; select (public.signup_notify_claim(null))->'items'->0->>'idem_key'")
ok "${C:0:7}" "signup-" "الوظيفة (service_role) تحجز الإشعار بمفتاح عدم تكرار"
NU=$(V "select id from auth.users where email='new@example.test'")
V "set role service_role; select public.signup_notify_result('$NU',true,'re_test',200,null,false)" >/dev/null
ok "$(V "select status from public.signup_notify_queue where user_id='$NU'")" sent "تسجيل الإرسال الناجح"
psql -X -q -d $DB -c "update auth.users set last_sign_in_at=now() where id='$NU'; update auth.users set last_sign_in_at=now()+interval '1 minute' where id='$NU'" >/dev/null
ok "$(V "select count(*) from public.signup_notify_queue where user_id='$NU'")/$(V "set role service_role; select jsonb_array_length((public.signup_notify_claim(null))->'items')")" "1/0" "تسجيل الدخول مرتين: لا إشعار مكرر"
VN=$(psql -X -qtA -F'|' -d $DB -f $PK/23_verify_notify.sql 2>&1); ok "$(echo "$VN" | grep -c '|PASS')/$(echo "$VN" | grep '|FAIL' | cut -d'|' -f1)" "11/cron job active" "سكربت التحقق: 11 PASS (جدولة pg_cron غير متوفرة محليًا فقط)"
# التراجع
S1=$(V "$SNAP"); V "select public.signup_notify_configure(null,false)" >/dev/null
psql -X -q -d $DB -c "insert into auth.users(email) values('after-off@example.test')" >/dev/null
ok "$(V "select count(*) from public.signup_notify_queue where user_id=(select id from auth.users where email='after-off@example.test')")" 0 "التراجع مستوى 1: الإيقاف الفوري"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $PK/24_rollback_notify.sql >/dev/null 2>&1; ok $? 0 "التراجع مستوى 2 نجح"
ok "$(V "select count(*) from pg_trigger where tgname='signup_notify_enqueue'")/$(V "select count(*) from pg_trigger where tgname='on_auth_user_created'")" "0/1" "مشغّل الإشعار أُزيل ومشغّل الملفات باقٍ"
ok "$(V "select count(*) from auth.users")" 11 "كل الحسابات باقية بعد التراجع"
psql -X -q -d $DB -c "insert into auth.users(email) values('after-rb@example.test')" >/dev/null; ok "$(V "select count(*) from public.profiles where id=(select id from auth.users where email='after-rb@example.test')")" 1 "التسجيل يعمل بعد التراجع"

# ===== ب) لوحة الإدارة أولًا ثم الإشعارات (ترتيب النشر الموصى به) + العكس
mkdb prodnt2
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $AK/11_upgrade_admin_0010_0017.sql >/dev/null 2>&1; ok $? 0 "ب: لوحة الإدارة أولًا"
OUT=$(INST); ok "$(echo "$OUT" | grep -c 'NOTIFY INSTALL OK')" 1 "ب: ثم الإشعارات"
ok "$(V "select to_regprocedure('public.admin_signup_notify_status()') is not null and has_function_privilege('authenticated','public.admin_signup_notify_status()','execute')")" t "ب: حالة الإشعارات متاحة داخل لوحة الإدارة (محمية بالصلاحيات)"
ok "$(psql -X -qtA -F'|' -d $DB -f $AK/13_verify_admin.sql | grep -v '0016 notifications not installed' | grep -c '|FAIL')" 0 "ب: تحقق لوحة الإدارة سليم مع وجود الإشعارات"
mkdb prodnt3
INST >/dev/null; psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $AK/11_upgrade_admin_0010_0017.sql >/dev/null 2>&1; ok $? 0 "ج: الإشعارات أولًا ثم لوحة الإدارة"
INST >/dev/null; ok "$(V "select to_regprocedure('public.admin_signup_notify_status()') is not null")" t "ج: إعادة تشغيل 21 بعد اللوحة تضيف حالة الإشعارات للوحة"
echo "PROD-NOTIFY-PG16: $pass passed, $fail failed"; [ $fail = 0 ]
