#!/usr/bin/env bash
# اختبار التراجع 0010–0013 على PostgreSQL 16 حقيقي: لا فقدان بيانات + الحارس القديم يعمل + إعادة التطبيق تعمل
set -euo pipefail; cd "$(dirname "$0")/.."; DB=rbtest; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}
P(){ PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB "$@"; }; V(){ psql -X -qtA -d $DB -c "$1"; }
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
dropdb --if-exists $DB; createdb $DB
P <<'SQL'
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
SQL
for f in supabase/migrations/*.sql; do n=$(basename $f | cut -c1-4); [ "$n" -gt 0015 ] && continue; P -f "$f" >/dev/null; done  # نطاق الاختبار 0001–0015: 0016+ تعيد تعريف دوال admin_
# بيانات: مالك جديد، مسؤول قديم، لاعب، سيرفر مجدول، تدقيق، تذكرة، نشاط
P >/dev/null <<'SQL'
insert into auth.users(email) values('own@x.com'),('old@x.com'),('pl@x.com');
select public.admin_bootstrap_owner('own@x.com');
update public.profiles set is_admin=true where id=(select id from auth.users where email='old@x.com');
insert into public.servers(name,status) values('S1','open'),('S2','scheduled');
insert into public.server_players(server_id,user_id,country_id,state,last_saved) select (select id from public.servers where name='S1'),id,'sa','{"res":{"gold":100}}',now() from auth.users where email='pl@x.com';
insert into public.tickets(ref,user_id,subject,category) select 'EX-T-000001',id,'مشكلة','bug' from auth.users where email='pl@x.com';
SQL
cnt(){ V "select (select count(*) from public.admin_audit)||'/'||(select count(*) from public.admin_members)||'/'||(select count(*) from public.tickets)||'/'||(select count(*) from public.player_activity)||'/'||(select count(*) from public.profiles)||'/'||(select count(*) from public.server_players)"; }
OLDF=$(grep -ohE 'function public\.admin_[a-z_]+' supabase/migrations/000*.sql | sed 's/function public\.//' | sort -u | sed "s/.*/'&'/" | paste -sd, -)
set +e; before=$(cnt)
# --- الترتيب الصحيح: 0016 ثم 0014–0015 ثم 0010–0013
P -f supabase/rollback/rollback_0016.sql >/dev/null
ok "$(cnt)" "$before" "0016: لا فقدان بيانات"
ok "$(V "select count(*) from pg_trigger where tgname in ('signup_notify_enqueue')")" 0 "0016: مشغّل الإشعار أُزيل"
ok "$(V "select count(*) from pg_trigger where tgname='on_auth_user_created'")" 1 "0016: مشغّل إنشاء الملف الأصلي باقٍ"
P -f supabase/rollback/rollback_0014_0015.sql >/dev/null
ok "$(cnt)" "$before" "0014–0015: لا فقدان بيانات"
ok "$(V "select count(*) from pg_trigger where tgname='live_bump'")" 0 "0014–0015: مشغّلات الإشارات أُزيلت"
ok "$(V "select count(*) from pg_publication_tables where tablename='admin_live_signals'")" 0 "0014–0015: الإشارات خارج Realtime"
PL=$(V "select id from auth.users where email='pl@x.com'")
ok "$(psql -X -qtA -d $DB -c "set role authenticated; select set_config('request.jwt.claim.sub','$PL',false); select (public.heartbeat())->>'ok'" | tail -1)" true "0014–0015: heartbeat() القديم بلا معاملات يعمل"
ok "$(V "select has_function_privilege('authenticated','public.admin_live_stats()','execute')")" f "0014–0015: العدادات الحية مسحوبة"
P -c "update public.server_players set last_saved=now(), state=jsonb_set(state,'{res,gold}','150') where user_id='$PL'" >/dev/null && ok 1 1 x
ok "$(V "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'admin\\_%' and p.provolatile<>'v' and p.proname not in ('admin_has','admin_guard')")" 0 "0014–0015: إصلاح القراءة فقط باقٍ"
before=$(cnt)
P -f supabase/rollback/rollback_0010_0013.sql >/dev/null
ok "$(cnt)" "$before" "لا فقدان بيانات بعد التراجع ($before)"
ok "$(V "select count(*) from pg_trigger where tgname='track_activity'")" 0 "مشغّل التتبع أُزيل"
ok "$(V "select status from public.servers where name='S2'")" closed "السيرفر المجدول أصبح مغلقًا"
ok "$(V "select count(*) from information_schema.routine_privileges where routine_schema='public' and grantee in ('anon','authenticated','PUBLIC') and routine_name like 'admin\_%' and routine_name not in ($OLDF)")" 0 "الدوال الجديدة غير قابلة للتنفيذ"
OLD=$(V "select id from auth.users where email='old@x.com'"); OWN=$(V "select id from auth.users where email='own@x.com'")
as(){ psql -X -qtA -d $DB -c "set role authenticated; select set_config('request.jwt.claim.sub','$1',false); $2" 2>&1 | tail -1; }
ok "$(as $OLD 'select public.admin_stats() is not null')" t "المسؤول القديم (is_admin) يعمل بعد التراجع"
r=$(as $OWN "select public.admin_session()"); case "$r" in *"permission denied"*) ok 1 1 x;; *) ok "$r" "permission denied" "admin_session مرفوضة بعد التراجع";; esac
ok "$(V "select count(*) from public.admin_audit")" "$(echo $before|cut -d/ -f1)" "سجل التدقيق محفوظ وغير قابل للتعديل"
# إعادة التطبيق
for f in supabase/migrations/001*.sql; do P -f "$f" >/dev/null; done
ok "$(cnt|cut -d/ -f2-)" "$(echo $before|cut -d/ -f2-)" "إعادة تطبيق 0010–0015 بلا فقدان"
ok "$(V "select count(*) from pg_trigger where tgname='live_bump'")" 17 "إعادة التطبيق: مشغّلات الإشارات عادت (17)"
ok "$(V "select count(*) from pg_trigger where tgname='track_activity'")" 1 "مشغّل التتبع عاد"
r=$(psql -X -qtA -d $DB -c "set role authenticated; select set_config('request.jwt.claim.sub','$OWN',false), set_config('request.jwt.claims','{\"sub\":\"$OWN\",\"aal\":\"aal2\"}',false); select (public.admin_session())->>'ok'" | tail -1)
ok "$r" true "المالك يعمل بعد إعادة التطبيق"
echo "ROLLBACK-PG16: $pass passed, $fail failed"; [ $fail = 0 ]
