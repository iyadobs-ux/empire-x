#!/usr/bin/env bash
# اختبار أساس v2 (0100) على PostgreSQL 16 محلي — بيانات اصطناعية فقط، بلا أي اتصال بـStaging/Production.
# التشغيل: PGPORT=5461 bash tests/v2-foundation.pg16.sh   (يبني نسخة baseline+0005-0009 ثم يطبّق 0100 [+0101 إن وُجدت])
set -uo pipefail; cd "$(dirname "$0")/../.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=${SIMDB:-v2sim}
P(){ PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB "$@"; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
# تنفيذ كمستخدم مصادق: as <uid> <sql>  -> آخر سطر أو ERROR
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
anon(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role anon" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }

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
sed -n 42,47p supabase/migrations/0011_admin_ops.sql | P -f - >/dev/null 2>&1
for f in 0010_admin_rbac 0011_admin_ops 0013_admin_business; do P -f supabase/migrations/$f.sql >/dev/null 2>&1; done
for f in supabase/migrations/0100_v2_foundation.sql supabase/migrations/0101_v2_decisions_quests.sql supabase/migrations/0102_v2_protection_ready_gate.sql supabase/migrations/0103_v2_economy_effects.sql supabase/migrations/0105_v2_military.sql supabase/migrations/0106_v2_alliances_trade.sql supabase/migrations/0107_v2_events_quests_season.sql supabase/migrations/0010_admin_rbac.sql supabase/migrations/0108_v2_shop_admin.sql supabase/migrations/0109_v2_synthetic_abuse.sql supabase/migrations/0110_v2_loot_cap_suggest.sql supabase/migrations/0111_v2_governance.sql supabase/migrations/0112_v2_economy_finance.sql supabase/migrations/0113_v2_bourse.sql supabase/migrations/0114_v2_industry.sql supabase/migrations/0115_v2_research.sql supabase/migrations/0116_v2_army_expansion.sql supabase/migrations/0117_v2_army_complete.sql supabase/migrations/0118_v2_security_diplomacy.sql supabase/migrations/0119_v2_rank_tour_sport.sql supabase/migrations/0120_v2_events_ach_season.sql supabase/migrations/0121_v2_social_shop_hardening.sql supabase/migrations/0122_v2_decisions_deleg_biz.sql supabase/migrations/0123_v2_search_path_hardening.sql supabase/migrations/0124_v2_season_award_guard.sql supabase/migrations/0125_v2_tax_range_fix.sql supabase/migrations/0126_v2_gold_sinks.sql supabase/migrations/0127_v2_build_queue.sql supabase/migrations/0128_v2_resource_exchange.sql supabase/migrations/0129_v2_urban_projects.sql supabase/migrations/0130_v2_resource_balance.sql supabase/migrations/0131_v2_defeat_protection.sql supabase/migrations/0132_v2_store_trial.sql supabase/migrations/0133_v2_notifications_support.sql supabase/migrations/0134_v2_indicator_explain.sql; do [ -f $f ] && { P -f $f >/dev/null 2>/tmp/mig.err; [ $? -eq 0 ] || echo "MIGFAIL $f $(head -c 200 /tmp/mig.err)"; }; done
