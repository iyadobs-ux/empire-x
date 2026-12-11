#!/usr/bin/env bash
# اختبار التراجع والاستعادة لـ 0100/0101 على PG16 محلي معزول: تطبيق ← تراجع ← لا بقايا v2 ← الجداول القديمة سليمة ← إعادة تطبيق.
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2rb
P(){ PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB "$@"; }; V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
dropdb --if-exists $DB 2>/dev/null; createdb $DB
P >/dev/null 2>&1 <<'SQL'
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,email_confirmed_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
SQL
P -f supabase/prod/_baseline_production_0001_0004.sql >/dev/null 2>&1; P -f supabase/prod/02_upgrade_0005_0009.sql >/dev/null 2>&1
BASE_T=$(V "select count(*) from pg_tables where schemaname='public'"); BASE_F=$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace")
BASE_S=$(V "select count(*) from game_settings")
P -f supabase/migrations/0100_v2_foundation.sql >/dev/null 2>&1; ok $? 0 "تطبيق 0100"
P -f supabase/migrations/0101_v2_decisions_quests.sql >/dev/null 2>&1; ok $? 0 "تطبيق 0101"
P -c "insert into auth.users(id,email) values ('11111111-1111-1111-1111-111111111111','r@t.test'); insert into profiles(id,display_name) values ('11111111-1111-1111-1111-111111111111','R') on conflict do nothing; insert into servers(id,name,max_players,status) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','T',100,'open'); select v2_seed_land('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',6)" >/dev/null
PRE_P=$(V "select count(*) from profiles"); PRE_SV=$(V "select count(*) from servers")
P -f supabase/rollback/rollback_0101.sql >/dev/null 2>&1; ok $? 0 "تنفيذ rollback_0101"
ok "$(V "select count(*) from pg_tables where schemaname='public' and tablename in ('v2_decision_defs','v2_decision_log','v2_quest_defs','v2_quest_progress')")" 0 "لا جداول 0101 بعد التراجع"
ok "$(V "select count(*) from information_schema.columns where table_name='empire_state' and column_name='ftue_welcomed'")" 0 "عمود ftue_welcomed أُزيل"
ok "$(V "select count(*) from pg_tables where schemaname='public' and tablename='empires'")" 1 "جداول 0100 باقية بعد تراجع 0101 فقط"
P -f supabase/rollback/rollback_0100.sql >/dev/null 2>&1; ok $? 0 "تنفيذ rollback_0100"
ok "$(V "select count(*) from pg_tables where schemaname='public'")" "$BASE_T" "عدد الجداول يعود للأساس ($BASE_T)"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace")" "$BASE_F" "عدد الدوال يعود للأساس ($BASE_F)"
ok "$(V "select count(*) from game_settings")" "$BASE_S" "إعدادات game_settings سليمة"
ok "$(V "select count(*) from profiles")" "$PRE_P" "بيانات profiles القديمة سليمة ($PRE_P)"
ok "$(V "select count(*) from servers")" "$PRE_SV" "بيانات servers القديمة سليمة ($PRE_SV)"
# استعادة: إعادة التطبيق تعمل
P -f supabase/migrations/0100_v2_foundation.sql >/dev/null 2>&1; ok $? 0 "إعادة تطبيق 0100"
P -f supabase/migrations/0101_v2_decisions_quests.sql >/dev/null 2>&1; ok $? 0 "إعادة تطبيق 0101"
ok "$(V "select count(*) from building_defs")" 7 "تعريفات المباني عادت"
echo "v2-rollback: pass=$pass fail=$fail"; [ $fail -eq 0 ]
