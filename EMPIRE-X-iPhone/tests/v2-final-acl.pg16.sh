#!/usr/bin/env bash
# اختبار 0146: DB من v2b8 + 0127–0142 (+0143–0145) ثم 0146؛ يتحقق من الإغلاق وعدم كسر المسارات وإعادة التطبيق والتراجع.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2fa_$$
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
run(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role $1" -c "select set_config('request.jwt.claim.sub','${2:-}',false)" -c "$3" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
psql -X -q -d $SRC -c "select 1" >/dev/null
trap 'dropdb --if-exists $DB 2>/dev/null' EXIT
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
psql -X -q -d $DB -c "alter default privileges for role postgres in schema public grant execute on functions to service_role" >/dev/null   # يحاكي Staging
psql -X -q -d $DB -c "grant execute on function public.game_status() to anon" >/dev/null   # Staging: anon يملكها
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/014{0,1,2,3,4,5}_*.sql; do ap $f >/dev/null; done
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 4"); U0=${B[0]% *}
OPEN="select count(*) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname<>'game_status' and (p.proacl is null or exists(select 1 from unnest(p.proacl) a where a::text like '=%' or a::text like 'anon=%'))"
ok "$(V "$OPEN" | awk '{print ($1>0)?1:0}')" 1 "قبل 0146: توجد دوال مفتوحة لـPUBLIC (تحقق صحة الاختبار)"
ok "$(ap supabase/migrations/0146_v2_final_acl_closure_DRAFT.sql)" 0 "تطبيق 0146"
ok "$(V "$OPEN")" 0 "لا دالة مفتوحة لـPUBLIC/anon"
ok "$(V "select count(*) from pg_proc where proname in ('v2_grant_ok','v2_shop_defs_chk','v2_purchases_receipt') and has_function_privilege('anon',oid,'execute')")" 0 "الدوال الثلاث مغلقة عن anon"
ok "$(V "select count(*) from pg_proc where proname in ('v2_grant_ok','v2_shop_defs_chk','v2_purchases_receipt') and has_function_privilege('authenticated',oid,'execute')")" 0 "الدوال الثلاث مغلقة عن authenticated"
ok "$(run authenticated $U0 "select v2_grant_ok('{\"gems\":5}'::jsonb)" | grep -c 'permission denied')" 1 "authenticated لا يستدعي v2_grant_ok"
ok "$(run anon "" "select game_status()" | grep -c 'permission denied')" 0 "anon ما زال يستدعي game_status"
ok "$(V "select count(*) from pg_proc where proname ~ '^v2_guard_' and has_function_privilege('service_role',oid,'execute')")" 0 "guard مغلقة عن service_role"
ok "$(V "select has_function_privilege('service_role','public.v2_econ_cancel_open_offers(text,boolean)','execute')")" t "v2_econ_cancel_open_offers تبقى لـservice_role"
ok "$(V "select has_function_privilege('service_role','public.v2_grant_ok(jsonb)','execute')")" t "v2_grant_ok تبقى لـservice_role"
ok "$(V "select count(*) from pg_proc where proname='admin_set_setting' and has_function_privilege('authenticated',oid,'execute')")" 2 "واجهات الإدارة ما زالت لـauthenticated"
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack','v2_trade_post','v2_trade_buy','v2_aid_send','v2_purchase_start','v2_purchase_confirm','v2_gems_speedup','v2_treaty_propose','v2_shop_list','v2_ally_info','log_error') and not has_function_privilege('authenticated',oid,'execute')")" 0 "RPC اللاعبين ما زالت مفتوحة لـauthenticated"
# دالة جديدة بعد 0146 لا تُمنح PUBLIC افتراضيًا
V "create function public.zz_probe() returns int language sql as 'select 1'" >/dev/null
ok "$(V "select has_function_privilege('anon','public.zz_probe()','execute')")" f "دالة مستقبلية: anon مغلق افتراضيًا"
V "drop function public.zz_probe()" >/dev/null
ok "$(ap supabase/migrations/0146_v2_final_acl_closure_DRAFT.sql)" 0 "إعادة تطبيق 0146 (idempotent)"
ok "$(ap supabase/rollback/rollback_0146.sql)" 0 "rollback_0146"
ok "$(V "select has_function_privilege('service_role','public.v2_guard_cap(uuid,numeric)','execute')")" t "التراجع يعيد service_role على المساعدات"
ok "$(ap supabase/migrations/0146_v2_final_acl_closure_DRAFT.sql)" 0 "إعادة تطبيق بعد التراجع"
ok "$(V "$OPEN")" 0 "الإغلاق عاد"
echo "v2-final-acl: pass=$pass fail=$fail"
