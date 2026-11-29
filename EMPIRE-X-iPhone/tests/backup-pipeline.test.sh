#!/usr/bin/env bash
# اختبار خط النسخ الاحتياطي كاملًا على خادم PostgreSQL محلي يحاكي الإنتاج (TLS + SCRAM + مستخدم postgres.<ref>).
# المتطلبات: خادم TLS على 5470 فيه بيانات اللعبة، خادم بلا TLS على 5450، خادم استعادة على 5433، PostgreSQL 16 bin. (انظر التقرير)
set -u; ROOT=$(cd "$(dirname "$0")/../.." && pwd); OPS=$ROOT/ops/backup; B=${PGBIN:-/usr/lib/postgresql/16/bin}
TPW=${TPW:?}; U=postgres.rjkytwrgtxrnpwkalfyv; LOG=/tmp/bt/all.log; : > $LOG; pass=0; fail=0
ok(){ if [ "$1" = 0 ]; then pass=$((pass+1)); echo "  ✔ $2"; else fail=$((fail+1)); echo "  ✘ FAIL $2"; fi; }
run_cc(){ local d; d=$(mktemp -d); ( cd $d && env -i PATH=$PATH HOME=$HOME PGBIN=$B RUNNER_TEMP=$d BACKUP_TEST_MODE=1 AUTH_RETRY_WAIT=${WAIT:-2} PROD_DB_URL="$1" PROD_DB_PASSWORD="${2:-}" ALLOW_NO_TLS="${ANT:-}" python3 $OPS/conn_check.py ) > $d/out 2>&1; echo $? > $d/rc; cat $d/out >> $LOG; echo $d; }
rc(){ cat $1/rc; }; has(){ grep -q -- "$2" $1/out; }
URL="postgresql://$U:$TPW@localhost:5470/postgres"
echo "== 1) بيانات اتصال صحيحة + خط كامل (لقطة، استعادة، تطابق، تشفير، تحقق)"
d=$(run_cc "$URL"); ok $(rc $d) "conn_check: نجاح"; has $d "الاتصال جاهز"; ok $? "رسالة الجاهزية"
( cd $d && export RUNNER_TEMP=$d PGBIN=$B REQ=20990101-0000 BACKUP_PASSPHRASE='test-passphrase-0123456789'
  dropdb -h localhost -p 5433 -U postgres --if-exists restore_test >/dev/null 2>&1; createdb -h localhost -p 5433 -U postgres restore_test
  bash $OPS/snapshot_dump.sh && bash $OPS/restore_verify.sh "postgresql://postgres@localhost:5433/restore_test" && bash $OPS/encrypt_verify.sh ) > $d/pipe 2>&1; r=$?; cat $d/pipe >> $LOG
ok $r "الخط الكامل نجح"; grep -q "exact match" $d/pipe; ok $? "تطابق تام للبصمة"; grep -q "decrypt round-trip = original" $d/pipe; ok $? "فك التشفير يطابق الأصل"
[ "$(ls $d/upload | sort | tr '\n' ' ')" = "SHA256SUMS.txt empirex-prod-20990101-0000.dump.gpg fingerprint-20990101-0000.txt " ]; ok $? "upload/ يحتوي فقط الملف المشفّر والـchecksum والبصمة"
[ ! -e $d/prod.dump ]; ok $? "لا نسخة غير مشفّرة بعد التشفير"
(cd $d/upload && sha256sum -c SHA256SUMS.txt >/dev/null); ok $? "checksum صحيح"
gpgconf --kill gpg-agent 2>/dev/null; printf 'wrong-passphrase-xxxxxxxxx' | gpg --batch --no-symkey-cache --pinentry-mode loopback --passphrase-fd 0 -d -o /dev/null $d/upload/*.gpg >/dev/null 2>&1; [ $? != 0 ]; ok $? "عبارة خاطئة لا تفك التشفير (بلا ذاكرة مؤقتة)"
printf 'test-passphrase-0123456789' | gpg --batch --no-symkey-cache --pinentry-mode loopback --passphrase-fd 0 -d $d/upload/*.gpg 2>/dev/null | $B/pg_restore --list >/dev/null; ok $? "العبارة الصحيحة تفك التشفير والملف قابل للاستعادة"
GOOD=$d
echo "== 2) كلمة مرور خاطئة (محاولتان ثم تشخيص)"
d=$(run_cc "postgresql://$U:WrongPassword12345678@localhost:5470/postgres"); [ $(rc $d) = 70 ]; ok $? "رمز الخروج 70 (كلمة مرور)"; has $d "المحاولتان رُفضتا"; ok $? "تشخيص: القيمة لا تطابق"; has $d 'رسالة الخادم: «'; ok $? "رسالة الخادم الأصلية ظاهرة"
echo "== 3) ذاكرة الـpooler المؤقتة (كلمة المرور تصبح صحيحة أثناء الانتظار)"
psql -h /tmp -p 5470 -U postgres -q -c "alter role \"$U\" password 'OldPassBeforeRotation99'"; (sleep 2; psql -h /tmp -p 5470 -U postgres -q -c "alter role \"$U\" password '$TPW'") &
d=$(WAIT=5 run_cc "$URL"); wait; ok $(rc $d) "نجح بعد الانتظار"; has $d "ذاكرة الـpooler المؤقتة"; ok $? "تشخيص: سبب ذاكرة مؤقتة"
echo "== 4) رابط غير صحيح"
d=$(run_cc "postgresql://"); [ $(rc $d) != 0 ]; ok $? "رابط فارغ المحتوى مرفوض ($(rc $d))"
d=$(run_cc "mysql://x:y@localhost/db"); [ $(rc $d) != 0 ]; ok $? "مخطط خاطئ مرفوض"
d=$(run_cc "postgresql://$U:[YOUR-PASSWORD]@localhost:5470/postgres"); [ $(rc $d) = 21 ]; ok $? "قالب [YOUR-PASSWORD]: مرفوض دون محاولة اتصال"
echo "== 5) محارف مخفية (نسخ من جوال عربي)"
d=$(run_cc "postgresql://$U:"$'‏'"$TPW@localhost:5470/postgres"); [ $(rc $d) = 21 ]; ok $? "علامة اتجاه في كلمة المرور: مكتشفة، ولا محاولة اتصال"; has $d "مخفية/اتجاه=1"; ok $? "تُذكر كفئة دون إظهار الحرف"
d=$(run_cc "postgresql://$U:WRONG@localhost:5470/postgres" "$TPW"); ok $(rc $d) "PROD_DB_PASSWORD منفصلة تُستخدم بدل كلمة مرور الرابط (بلا ترميز)"
echo "== 6) DNS / شبكة / TLS"
d=$(run_cc "postgresql://$U:$TPW@no-such-host.invalid:5432/postgres"); [ $(rc $d) = 40 ]; ok $? "DNS: مشكلة DNS"
d=$(run_cc "postgresql://$U:$TPW@localhost:5999/postgres"); [ $(rc $d) = 50 ]; ok $? "منفذ مغلق: مشكلة شبكة (رفض)"
d=$(run_cc "postgresql://$U:$TPW@10.255.255.1:5432/postgres"); [ $(rc $d) = 50 ]; ok $? "خادم لا يستجيب: مهلة"
d=$(run_cc "postgresql://$U:$TPW@localhost:5450/postgres"); [ $(rc $d) = 60 ]; ok $? "خادم بلا TLS: مشكلة SSL"
echo "== 7) صلاحيات"
d=$(run_cc "postgresql://limited.rjkytwrgtxrnpwkalfyv:$TPW@localhost:5470/postgres"); [ $(rc $d) = 80 ]; ok $? "مستخدم بلا قراءة profiles: صلاحيات غير كافية"; has $d "public.profiles"; ok $? "يُسمّي الجدول الناقص (الجداول قبل التسلسلات)"
echo "== 8) تمرير الأسرار ومنع المشاريع غير المصرّح بها"
d=$(run_cc ""); [ $(rc $d) = 10 ]; ok $? "سر فارغ: مشكلة تمرير الأسرار"
d=$( cd /tmp && dd=$(mktemp -d) && ( cd $dd && env -i PATH=$PATH PGBIN=$B RUNNER_TEMP=$dd PROD_DB_URL="postgresql://postgres.mcsnjftcjagrlfnwxlqs:x@aws-1-ap-northeast-2.pooler.supabase.com:5432/postgres" python3 $OPS/conn_check.py > out 2>&1; echo $? > rc ); echo $dd ); [ $(rc $d) = 30 ]; ok $? "Staging مرفوض (بدون وضع الاختبار)"
d=$( cd /tmp && dd=$(mktemp -d) && ( cd $dd && env -i PATH=$PATH PGBIN=$B RUNNER_TEMP=$dd PROD_DB_URL="postgresql://postgres.abcdefghijklmnopqrst:x@aws-1-ap-northeast-2.pooler.supabase.com:5432/postgres" python3 $OPS/conn_check.py > out 2>&1; echo $? > rc ); echo $dd ); [ $(rc $d) = 30 ]; ok $? "مشروع غريب مرفوض"
d=$( cd /tmp && dd=$(mktemp -d) && ( cd $dd && env -i PATH=$PATH PGBIN=$B RUNNER_TEMP=$dd PROD_DB_URL="postgresql://postgres.rjkytwrgtxrnpwkalfyv:x@evil.example.com:5432/postgres" python3 $OPS/conn_check.py > out 2>&1; echo $? > rc ); echo $dd ); [ $(rc $d) = 30 ]; ok $? "خادم غير Supabase مرفوض"
d=$( cd /tmp && dd=$(mktemp -d) && ( cd $dd && env -i PATH=$PATH PGBIN=$B RUNNER_TEMP=$dd PROD_DB_URL="postgresql://postgres.rjkytwrgtxrnpwkalfyv:x@aws-1-ap-northeast-2.pooler.supabase.com:6543/postgres" python3 $OPS/conn_check.py > out 2>&1; echo $? > rc ); echo $dd ); [ $(rc $d) = 31 ]; ok $? "Transaction pooler مرفوض"
echo "== 9) تصنيف رسائل Supavisor"
python3 - "$OPS/conn_check.py" <<'PY'
import re,sys
src=open(sys.argv[1]).read(); i=src.index('def classify'); j=src.index('def try_auth'); ns={}; exec(src[i:j],ns); c=ns['classify']
cases={'FATAL:  Tenant or user not found':'user','FATAL:  Circuit breaker open: too many authentication failures':'breaker','FATAL:  password authentication failed for user "postgres"':'password',
 'FATAL: (EAUTHQUERY) Authentication query failed':'pooler','FATAL:  database "x" does not exist':'db','timeout expired':'network','Connection refused':'network'}
bad=[m for m,k in cases.items() if c(m)[0]!=k]; print('  ✔ تصنيف',len(cases)-len(bad),'/',len(cases),'رسائل') if not bad else print('  ✘ FAIL تصنيف',bad); sys.exit(1 if bad else 0)
PY
ok $? "تصنيف رسائل Supavisor"
echo "== 10) انقطاع الاتصال أثناء النسخ"
psql -h /tmp -p 5470 -U postgres -q -c "create table if not exists public.zz_bulk as select g, md5(g::text)||repeat('x',400) t from generate_series(1,400000) g" 2>/dev/null
d=$(run_cc "$URL"); ( cd $d && export RUNNER_TEMP=$d PGBIN=$B; ( while :; do psql -h /tmp -p 5470 -U postgres -At -c "select pg_terminate_backend(pid) from pg_stat_activity where application_name='pg_dump' or (application_name='empirex-backup' and query ilike 'COPY%')" 2>/dev/null | grep -q t && break; sleep 0.05; done ) & K=$!; bash $OPS/snapshot_dump.sh; r=$?; kill $K 2>/dev/null; exit $r ) > $d/pipe 2>&1; r=$?; cat $d/pipe >> $LOG
[ $r != 0 ]; ok $? "انقطاع أثناء النسخ: فشل واضح"; [ ! -s $d/prod.dump ] && [ ! -d $d/upload ]; ok $? "لا ملف نسخ ولا مجلد رفع"; grep -q "انقطع النسخ\|تعذّر" $d/pipe; ok $? "رسالة السبب: $(grep -m1 '::error::' $d/pipe | cut -c1-60)"
psql -h /tmp -p 5470 -U postgres -q -c "drop table if exists public.zz_bulk"
echo "== 11) فشل الاستعادة"
d=$(run_cc "$URL"); ( cd $d && export RUNNER_TEMP=$d PGBIN=$B REQ=x BACKUP_PASSPHRASE='test-passphrase-0123456789'; dropdb -h localhost -p 5433 -U postgres --if-exists restore_test >/dev/null 2>&1; createdb -h localhost -p 5433 -U postgres restore_test; psql -h localhost -p 5433 -U postgres -d restore_test -q -c "create table public.profiles(x int)"; bash $OPS/snapshot_dump.sh >/dev/null && bash $OPS/restore_verify.sh "postgresql://postgres@localhost:5433/restore_test" ) > $d/pipe 2>&1; r=$?; cat $d/pipe >> $LOG
[ $r != 0 ]; ok $? "استعادة فاشلة: توقف"; grep -q "critical=[1-9]" $d/pipe; ok $? "أخطاء مهمة مُعدّة"; [ ! -d $d/upload ]; ok $? "لا رفع"
echo "== 12) فشل التشفير"
d=$(mktemp -d); cp $GOOD/src_fp.txt $d/; printf 'PGDMP fake' > $d/prod.dump; mkdir -p $d/shim; printf '#!/bin/sh\nexit 2\n' > $d/shim/gpg; chmod +x $d/shim/gpg
( cd $d && PATH=$d/shim:$PATH REQ=x BACKUP_PASSPHRASE='test-passphrase-0123456789' bash $OPS/encrypt_verify.sh ) > $d/pipe 2>&1; r=$?; cat $d/pipe >> $LOG
[ $r != 0 ] && [ -z "$(ls -A $d/upload 2>/dev/null)" ]; ok $? "gpg يفشل: لا ملف في upload/"
d=$(mktemp -d); cp $GOOD/src_fp.txt $d/; printf 'PGDMP fake' > $d/prod.dump; ( cd $d && REQ=x BACKUP_PASSPHRASE='short' bash $OPS/encrypt_verify.sh ) > $d/pipe 2>&1; [ $? != 0 ]; ok $? "عبارة قصيرة: رفض"
d=$(mktemp -d); cp $GOOD/src_fp.txt $d/; ( cd $d && REQ=x BACKUP_PASSPHRASE='test-passphrase-0123456789' bash $OPS/encrypt_verify.sh ) > $d/pipe 2>&1; [ $? != 0 ]; ok $? "لا ملف نسخ مكتمل: رفض التشفير"
echo "== 13) منع تسريب الأسرار (كل المخرجات)"
ENC=$(python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1],safe=''))" "$TPW")
cat /tmp/tmp.*/out /tmp/tmp.*/pipe 2>/dev/null >> $LOG
! grep -av "^::add-mask::" $LOG | grep -aF -e "$TPW" -e "$ENC" -e "test-passphrase-0123456789" -e "OldPassBeforeRotation99" -e "WrongPassword12345678" >/dev/null; ok $? "لا كلمة مرور ولا عبارة تشفير في أي مخرج ($(wc -l < $LOG) سطرًا)"
! grep -aE "postgresql://[^ ]*:[^ @]+@" $LOG | grep -v "postgres@localhost:5433\|postgres@/restore_test" >/dev/null; ok $? "لا رابط اتصال كامل في المخرجات"
! grep -raF "$TPW" $GOOD/upload >/dev/null; ok $? "لا سر داخل ملفات الرفع"
! grep -a "^::add-mask::" $LOG | grep -aq "://"; ok $? "أوامر الإخفاء لا تحتوي رابطًا"
echo "BACKUP-PIPELINE: $pass passed, $fail failed"; [ $fail = 0 ]
