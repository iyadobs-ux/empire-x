#!/usr/bin/env bash
# استعادة في قاعدة مؤقتة معزولة ثم: (1) لا خطأ استعادة مهم، (2) كل جدول موجود، (3) تطابق تام للأعداد وبصمة البيانات (md5) مع اللقطة.
# الاستخدام: restore_verify.sh <target_url>
set -euo pipefail
T="$1"; PGBIN=${PGBIN:-/usr/lib/postgresql/17/bin}; export PATH="$PGBIN:$PATH"
psql "$T" -X -q -v ON_ERROR_STOP=1 -c "create schema if not exists auth; create schema if not exists extensions;
  create extension if not exists \"uuid-ossp\" schema extensions; create extension if not exists pgcrypto schema extensions;
  do \$\$ declare n text; begin foreach n in array array['anon','authenticated','service_role','supabase_admin','supabase_auth_admin','authenticator','dashboard_user','supabase_realtime_admin','supabase_storage_admin','pgbouncer'] loop
    if not exists(select 1 from pg_roles where rolname=n) then execute format('create role %I nologin',n); end if; end loop; end \$\$;"
set +e; pg_restore -d "$T" --no-owner --no-privileges -n public -n auth prod.dump > restore.log 2>&1; rc=$?; set -e
python3 - restore.log <<'PY'
import re,sys
# المسموح فقط: أوامر كائنات Supabase المُدارة التي لا تحمل بيانات (النشر اللحظي، التعليقات، الصلاحيات/الملكية، الامتدادات، مشغلات الأحداث).
# أي خطأ آخر (جدول، بيانات COPY، قيد، فهرس، دالة، سياسة، نوع، تسلسل) = فشل.
ALLOWED=re.compile(r'^\s*(ALTER PUBLICATION|CREATE PUBLICATION|COMMENT ON|SECURITY LABEL|GRANT|REVOKE|ALTER DEFAULT PRIVILEGES|CREATE EXTENSION|ALTER EXTENSION|CREATE EVENT TRIGGER|ALTER EVENT TRIGGER|ALTER \S+( \S+)? .* OWNER TO)\b',re.I)
L=open(sys.argv[1],encoding='utf-8',errors='replace').read().splitlines()
ok=0; bad=[]; i=0
while i<len(L):
    l=L[i]
    if 'pg_restore: error:' in l and 'errors ignored on restore' not in l:
        cmd=''
        for k in range(i+1,min(i+4,len(L))):
            if L[k].startswith('Command was:'): cmd=L[k][len('Command was:'):].strip(); break
        if cmd and ALLOWED.match(cmd): ok+=1
        else: bad.append(l.split('error:',1)[1].strip()[:160]+(' | '+cmd[:120] if cmd else ' | (بلا أمر)'))
    i+=1
print(f"restore errors: allowed(managed, no data)={ok} critical={len(bad)}")
for b in bad: print("::error::خطأ استعادة مهم: "+b)
sys.exit(1 if bad else 0)
PY
psql "$T" -X -At -q -F' ' -v ON_ERROR_STOP=1 -f fp.sql > dst_fp.txt || { echo "::error::جدول مفقود في الاستعادة"; exit 1; }
if diff -u src_fp.txt dst_fp.txt > fp.diff; then
  echo "FINGERPRINT: $(wc -l < src_fp.txt) tables, exact match (rows + md5)"; awk '{print "  "$1" rows="$2" md5="substr($3,1,10)"…"}' dst_fp.txt
else
  echo "::error::عدم تطابق بين اللقطة والاستعادة:"; sed 's/^/  /' fp.diff | grep -E '^\s+[-+][a-z]' | awk '{print $1,$2,"rows="$3}'; exit 1
fi
echo "RESTORE TEST: OK"
