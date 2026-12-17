#!/usr/bin/env bash
# الدفعة 9: ثوابت الأمان على كتالوج PG16 محلي بعد 0135+0136 + عزل بين اللاعبين. يتطلب قاعدة قالب كاملة (يبنيها v2-batch8.pg16.sh باسم v2b8).
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; T=${TEMPLATE:-v2b8}; DB=v2b9sec
V(){ psql -X -qtA -d $DB -c "$1"; }; pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $T $DB || { echo "لا قالب $T"; exit 2; }
for m in 0135_v2_batch8_acl_hardening 0136_v2_batch9_trigger_acl; do psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/migrations/$m.sql >/dev/null 2>&1; ok $? 0 "تطبيق $m"; done
F="from pg_proc p where pronamespace='public'::regnamespace and prokind='f'"
ok "$(V "select count(*) $F and proname<>'game_status' and has_function_privilege('anon',p.oid,'execute')")" 0 "anon لا ينفّذ أي دالة عدا game_status"
ok "$(V "select count(*) $F and prorettype='trigger'::regtype and has_function_privilege('authenticated',p.oid,'execute')")" 0 "دوال المشغّلات محجوبة عن authenticated"
ok "$(V "select count(*) $F and prosecdef and not exists(select 1 from unnest(coalesce(proconfig,'{}')) c where c like 'search_path=%')")" 0 "كل SECURITY DEFINER لها search_path"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity and relname not like 'sim\\_%'")" 0 "RLS مفعّل على كل الجداول (عدا جداول المحاكاة المؤقتة)"
ok "$(V "select count(*) from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('INSERT','UPDATE','DELETE','TRUNCATE')")" 0 "لا كتابة مباشرة على الجداول من العميل"
ok "$(V "select count(*) from pg_policies where schemaname='public' and cmd<>'SELECT' and (qual='true' or with_check='true')")" 0 "لا سياسات كتابة مفتوحة"
# تراجع ثم إعادة
psql -X -q -d $DB -f supabase/rollback/rollback_0136.sql >/dev/null 2>&1; ok $? 0 "تراجع 0136"
ok "$(V "select count(*)>0 $F and prorettype='trigger'::regtype and has_function_privilege('authenticated',p.oid,'execute')")" t "التراجع يعيد الحالة السابقة"
dropdb $DB; echo "v2-batch9-security: pass=$pass fail=$fail"; [ $fail = 0 ]
