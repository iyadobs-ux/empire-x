#!/usr/bin/env bash
# اختبار 0147: DB من v2b8 + 0127–0146 ثم 0147: تثبيت search_path، لا تغيير في ACL/السلوك، idempotent، تراجع، إعادة تطبيق، وأعلام الحراسة تعمل كما قبل.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2s7_$$; SRC=${SRCDB:-v2b8}
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }; ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
trap 'dropdb --if-exists $DB 2>/dev/null' EXIT
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
psql -X -q -d $DB -c "alter default privileges for role postgres in schema public grant execute on functions to service_role" -c "grant execute on function public.game_status() to anon" >/dev/null
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/014{0,1,2,3,4,5,6}_*.sql; do ap $f >/dev/null; done
Q="select count(*) from pg_proc where pronamespace='public'::regnamespace and proname in ('v2_guard_flow_ro','v2_guard_ref') and proconfig::text like '%search_path%'"
ACL="select md5(string_agg(proname||coalesce(proacl::text,'-'),'|' order by oid::regprocedure::text)) from pg_proc where pronamespace='public'::regnamespace"
ok "$(V "$Q")" 0 "قبل 0147: search_path غير مثبّت (صحة الاختبار)"; B=$(V "$ACL")
ok "$(ap supabase/migrations/0147_v2_guard_search_path_DRAFT.sql)" 0 "تطبيق 0147"
ok "$(V "$Q")" 2 "search_path مثبّت على الدالتين"
ok "$(V "$ACL")" "$B" "ACL لم يتغيّر"
ok "$(V "select count(*) from pg_proc where proname in ('v2_guard_flow_ro','v2_guard_ref') and has_function_privilege('authenticated',oid,'execute')")" 0 "الدالتان ما زالتا مغلقتين عن authenticated"
ok "$(ap supabase/migrations/0147_v2_guard_search_path_DRAFT.sql)" 0 "idempotent"
ok "$(ap supabase/rollback/rollback_0147.sql)" 0 "rollback_0147"
ok "$(V "$Q")" 0 "التراجع أزال التثبيت"
ok "$(V "$ACL")" "$B" "ACL بعد التراجع مطابق"
ok "$(ap supabase/migrations/0147_v2_guard_search_path_DRAFT.sql)" 0 "إعادة التطبيق"
ok "$(V "select v2_num('v2.guard_trade_on',0)")" 0 "العلم guard_trade_on ما زال 0"
echo "v2-0147: pass=$pass fail=$fail"
