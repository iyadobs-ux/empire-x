#!/usr/bin/env bash
# اختبار 0143 (ترجمة إنجليزية من مصدر البيانات): تطبيق/تراجع/إعادة، صلاحيات anon/authenticated/service_role، عدم المساس بجداول اللاعبين. PG16 محلي فقط.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2i18n
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }; ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
asr(){ psql -X -qtA -d $DB -c "set role $1" -c "$2" 2>&1 | grep -c 'permission denied'; }
M=supabase/migrations/0143_v2_i18n_en_DRAFT.sql; R=supabase/rollback/rollback_0143.sql
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source db"; exit 1; }
PL0=$(V "select md5(string_agg(x,',')) from (select id::text||amount::text x from empire_resources order by 1) q")
ok "$(ap $M)" 0 "تطبيق 0143"; N=$(V "select count(*) from v2_i18n_en"); ok "$([ $N -ge 60 ] && echo y)" y "بذور الترجمة ($N)"
ok "$(V "select count(*) from jsonb_object_keys(v2_i18n_en())")" "$N" "الدالة تعيد كل المفاتيح"
ok "$(V "select v2_i18n_en()->>'يدعم الاستقرار؛ يُربط بالدبلوماسية لاحقًا'")" "Supports stability; linked to diplomacy later" "ترجمة معروفة"
ok "$(asr anon "select v2_i18n_en()")" 1 "anon لا يستدعي الدالة"
ok "$(asr anon "select * from v2_i18n_en")" 1 "anon لا يقرأ الجدول"
ok "$(asr authenticated "select * from v2_i18n_en")" 1 "authenticated لا يقرأ الجدول مباشرة"
ok "$(asr authenticated "insert into v2_i18n_en values ('x','y')")" 1 "authenticated لا يكتب"
ok "$(asr authenticated "select jsonb_typeof(v2_i18n_en())")" 0 "authenticated يستدعي الدالة"
ok "$(V "select count(*) from pg_proc where proname='v2_i18n_en' and prosecdef and proconfig::text like '%search_path=public%'")" 1 "SECURITY DEFINER مع search_path ثابت"
ok "$(ap $M)" 0 "إعادة التطبيق (idempotent)"; ok "$(V "select count(*) from v2_i18n_en")" "$N" "لا تكرار بعد إعادة التطبيق"
ok "$(ap $R)" 0 "تراجع"; ok "$(V "select to_regclass('public.v2_i18n_en') is null")" t "الجدول أُزيل"; ok "$(V "select count(*) from pg_proc where proname='v2_i18n_en'")" 0 "الدالة أُزيلت"
ok "$(ap $M)" 0 "إعادة تطبيق بعد التراجع"; ok "$(V "select count(*) from v2_i18n_en")" "$N" "البذور كاملة بعد الإعادة"
ok "$(V "select md5(string_agg(x,',')) from (select id::text||amount::text x from empire_resources order by 1) q")" "$PL0" "أرصدة اللاعبين لم تتغير"
echo "v2-i18n: pass=$pass fail=$fail"; dropdb --if-exists $DB; [ $fail = 0 ]
