#!/usr/bin/env bash
# نسخ متسق: لقطة واحدة (pg_export_snapshot) يُؤخذ منها الملف وبصمة البيانات معًا، فتطابق الأعداد مطلوب حرفيًا حتى أثناء اللعب.
# الاتصال بمعاملات منفصلة وملف كلمة مرور خاص (أنشأها conn_check.py)، لا برابط كامل. لا يطبع أي سر.
# مخرجات: prod.dump  tables.txt  fp.sql  src_fp.txt
set -euo pipefail
PGBIN=${PGBIN:-/usr/lib/postgresql/17/bin}; export PATH="$PGBIN:$PATH"
E="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/pg/env"; [ -f "$E" ] || { echo "::error::شغّل conn_check.py أولًا (لا توجد معاملات اتصال مُتحقق منها)"; exit 1; }
# shellcheck disable=SC1090
source "$E"; unset PROD_DB_URL PROD_DB_PASSWORD PGPASSWORD; export PGAPPNAME=empirex-backup
fail(){ echo "::error::$1"; [ -n "${2:-}" ] && echo "   رسالة الخادم: $(printf '%s' "$2" | sed -E 's/connection to server at "[^"]*" \([^)]*\), //' | tail -1 | cut -c1-220)"; exit 1; }
SET="set timezone='UTC'; set datestyle='ISO, YMD'; set intervalstyle='postgres'; set extra_float_digits=3; set bytea_output='hex';"
coproc HOLD { psql -X -At -q -v ON_ERROR_STOP=1 2>&1; }
echo "begin isolation level repeatable read read only; select 'SNAP:'||pg_export_snapshot();" >&"${HOLD[1]}"
SNAP=""; while read -r -t 60 line <&"${HOLD[0]}"; do case "$line" in SNAP:*) SNAP=${line#SNAP:}; break;; *ERROR*|*FATAL*|*error:*) fail "تعذّر فتح جلسة اللقطة" "$line";; esac; done
[ -n "$SNAP" ] || fail "تعذّر إنشاء اللقطة (لا استجابة خلال 60 ثانية)"
echo "snapshot exported"
IN="begin isolation level repeatable read read only; set transaction snapshot '$SNAP'; $SET"
out=$(psql -X -At -q -v ON_ERROR_STOP=1 -c "$IN" -c "select format('%I.%I',schemaname,tablename) from pg_tables where schemaname='public' or (schemaname='auth' and tablename in ('users','identities')) order by 1" -c "commit" 2>&1) || fail "تعذّر قراءة قائمة الجداول" "$out"
printf '%s\n' "$out" > tables.txt
grep -qx 'auth.users' tables.txt && grep -qx 'public.server_players' tables.txt && grep -qx 'public.profiles' tables.txt || fail "جداول أساسية غير موجودة — هل هذه قاعدة EMPIRE X للإنتاج؟"
{ echo "$SET"; while read -r t; do echo "select '$t', count(*), md5(coalesce(string_agg(x::text, chr(10) order by x::text collate \"C\"),'')) from $t x;"; done < tables.txt; } > fp.sql
out=$(psql -X -At -q -F' ' -v ON_ERROR_STOP=1 -c "$IN" -f <(tail -n +2 fp.sql) -c "commit" 2>&1) || fail "تعذّر حساب بصمة البيانات" "$out"
printf '%s\n' "$out" > src_fp.txt
[ "$(wc -l < src_fp.txt)" = "$(wc -l < tables.txt)" ] || fail "بصمة ناقصة"
out=$(pg_dump --snapshot="$SNAP" -Fc -Z 9 --no-comments -f prod.dump 2>&1) || { rm -f prod.dump; fail "انقطع النسخ أو فشل (لن يُرفع أي ملف)" "$out"; }
pg_restore --list prod.dump > toc.txt 2>/dev/null || { rm -f prod.dump; fail "ملف النسخ تالف أو غير مكتمل"; }
echo "commit;" >&"${HOLD[1]}"; exec {HOLD[1]}>&-; wait "$HOLD_PID" 2>/dev/null || true
echo "tables: $(wc -l < tables.txt)  dump bytes: $(stat -c %s prod.dump)"
awk '{print "source", $1, "rows="$2}' src_fp.txt
