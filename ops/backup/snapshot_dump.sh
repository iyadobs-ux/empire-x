#!/usr/bin/env bash
# نسخ متسق: لقطة واحدة (pg_export_snapshot) يُؤخذ منها الملف وبصمة البيانات معًا، فتطابق الأعداد مطلوب حرفيًا حتى أثناء اللعب.
# يتطلب اتصال Session (منفذ 5432 من Session pooler أو مباشر)، لا Transaction pooler (6543).
# مخرجات: prod.dump  tables.txt  fp.sql  src_fp.txt
set -euo pipefail
: "${PROD_DB_URL:?}"; PGBIN=${PGBIN:-/usr/lib/postgresql/17/bin}; export PATH="$PGBIN:$PATH"
SET="set timezone='UTC'; set datestyle='ISO, YMD'; set intervalstyle='postgres'; set extra_float_digits=3; set bytea_output='hex';"
coproc HOLD { psql "$PROD_DB_URL" -X -At -q -v ON_ERROR_STOP=1 2>&1; }
echo "begin isolation level repeatable read read only; select 'SNAP:'||pg_export_snapshot();" >&"${HOLD[1]}"
SNAP=""; while read -r -t 60 line <&"${HOLD[0]}"; do case "$line" in SNAP:*) SNAP=${line#SNAP:}; break;; *"password authentication failed"*) echo "::error::كلمة مرور القاعدة في PROD_DB_URL غير صحيحة (شكل الرابط سليم). أعد تعيينها من Supabase واستخدم حروفًا وأرقامًا فقط، وانتظر دقيقتين قبل المحاولة"; exit 1;; *"Tenant or user not found"*) echo "::error::اسم المستخدم أو المنطقة غير صحيحة: انسخ رابط Session pooler كما هو من Supabase"; exit 1;; *ERROR*|*FATAL*|*error:*) echo "::error::$line"; exit 1;; esac; done
[ -n "$SNAP" ] || { echo "::error::تعذّر إنشاء اللقطة"; exit 1; }
echo "snapshot exported"
IN="begin isolation level repeatable read read only; set transaction snapshot '$SNAP'; $SET"
# الجداول المهمة: auth.users و auth.identities وكل جداول public
psql "$PROD_DB_URL" -X -At -q -v ON_ERROR_STOP=1 -c "$IN" -c "select format('%I.%I',schemaname,tablename) from pg_tables where schemaname='public' or (schemaname='auth' and tablename in ('users','identities')) order by 1" -c "commit" > tables.txt
grep -qx 'auth.users' tables.txt && grep -qx 'public.server_players' tables.txt && grep -qx 'public.profiles' tables.txt || { echo "::error::جداول أساسية غير موجودة"; exit 1; }
{ echo "$SET"; while read -r t; do echo "select '$t', count(*), md5(coalesce(string_agg(x::text, chr(10) order by x::text collate \"C\"),'')) from $t x;"; done < tables.txt; } > fp.sql
psql "$PROD_DB_URL" -X -At -q -F' ' -v ON_ERROR_STOP=1 -c "$IN" -f <(tail -n +2 fp.sql) -c "commit" > src_fp.txt
pg_dump "$PROD_DB_URL" --snapshot="$SNAP" -Fc -Z 9 --no-comments -f prod.dump
echo "commit;" >&"${HOLD[1]}"; exec {HOLD[1]}>&-; wait "$HOLD_PID" 2>/dev/null || true
echo "tables: $(wc -l < tables.txt)  dump bytes: $(stat -c %s prod.dump)"
awk '{print "source", $1, "rows="$2}' src_fp.txt
