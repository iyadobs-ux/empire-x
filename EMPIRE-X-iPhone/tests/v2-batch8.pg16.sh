#!/usr/bin/env bash
# 0135 (الدفعة 8): تقوية ACL — anon/PUBLIC لا ينفّذ إلا game_status؛ authenticated كما كان؛ تراجع كامل — PG16 محلي فقط
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2b8}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
Q="select count(*) from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and proname<>'game_status' and (has_function_privilege('anon',p.oid,'execute') or has_function_privilege('public',p.oid,'execute'))"
AU="select count(*) from pg_proc p where pronamespace='public'::regnamespace and prokind='f' and has_function_privilege('authenticated',p.oid,'execute')"
GS="select has_function_privilege('anon','public.game_status()','execute')"; BG=$(V "$GS"); BQ=$(V "$Q"); BA=$(V "$AU"); ok "$([ "$BQ" -gt 0 ] && echo yes)" yes "قبل 0135: توجد دوال مكشوفة لـanon/PUBLIC ($BQ)"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/migrations/0135_v2_batch8_acl_hardening.sql >/dev/null 2>&1; ok $? 0 "تطبيق 0135"
ok "$(V "$Q")" 0 "بعد 0135: لا دالة مكشوفة لـanon/PUBLIC سوى game_status"
ok "$(V "$AU")" "$BA" "authenticated: عدد الدوال القابلة للتنفيذ ثابت ($BA)"
ok "$(V "$GS")" "$BG" "game_status لم تتغير صلاحيتها ($BG)"
ok "$(V "select count(*) from pg_proc where proname='v2_notif_cat_of' and proconfig is null")" 0 "v2_notif_cat_of لها search_path ثابت"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/migrations/0135_v2_batch8_acl_hardening.sql >/dev/null 2>&1; ok $? 0 "إعادة 0135 آمنة (idempotent)"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/rollback/rollback_0135.sql >/dev/null 2>&1; ok $? 0 "تطبيق التراجع"
ok "$(V "$Q")" "$BQ" "بعد التراجع: عادت الحالة السابقة ($BQ)"
ok "$(V "select to_regclass('public.v2_b8_acl_backup') is null")" t "جدول النسخة أُزيل"
echo "v2-batch8: pass=$pass fail=$fail"
