#!/usr/bin/env bash
# اختبار مصالحة الاستعادة (docs/v2/tools/econ_restore_reconcile.sql) على PG16 محلي. بيانات اصطناعية فقط.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2rcn_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
T=../docs/v2/tools/econ_restore_reconcile.sql; M0=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; CSV=/tmp/v2rcn_ledger.csv
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }; IR(){ V "select floor(amount) from empire_resources where empire_id='$1' and res_code='iron'"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB; psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $M0 >/dev/null 2>&1
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select eid from sim_bots order by uid limit 6"); X=${B[4]}; N=${B[0]}; O=${B[1]}; F=${B[2]}; L=${B[3]}
V "update game_settings set value='1' where key='v2.econ_starter_on'; delete from v2_econ_state; update empires set created_at=now() where id in ('$N','$F','$L'); update empires set created_at=now()-interval '20 days' where id='$O'; update empire_resources set amount=25000 where res_code='iron' and empire_id in ('$N','$O','$F','$L'); update empires set created_at=now() where id='$X'; update empire_resources set amount=31000 where res_code='iron' and empire_id='$X'" >/dev/null
psql -X -q -v ON_ERROR_STOP=1 -d $DB -v mode=install -f $T >/dev/null 2>&1; ok "$?" 0 "تركيب الدفتر"; psql -X -q -v ON_ERROR_STOP=1 -d $DB -v mode=install -f $T >/dev/null 2>&1; ok "$?" 0 "تركيب مكرر idempotent"
# اللاعب N يستلم الحزمة؛ الدفتر يلتقط
V "select v2_settle_at('$N', now())" >/dev/null; ok "$(IR $N iron)" 35000 "N استلم الحزمة"; ok "$(V "select count(*) from v2_reward_ledger where empire_id='$N'")" 1 "الدفتر سجّل المنح"
ok "$(psql -X -qtA -d $DB -c "delete from v2_reward_ledger" 2>&1 | grep -c REWARD_LEDGER_APPEND_ONLY)" 1 "الدفتر إلحاقي"
psql -X -q -d $DB -v mode=export -f $T > $CSV 2>/dev/null; ok "$(wc -l < $CSV)" 2 "تصدير CSV (رأس + سطر)"
# F: منحة ثانية سابقة وُجد في الدفتر الخارجي لكن حديده عاد للخط الأساسي (استعادة كاملة للموارد)
echo "$F,starter,$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> $CSV
# ===== محاكاة استعادة انتقائية: v2_econ_state من نسخة قبل المنح، وموارد/دفتر من بعدها =====
V "set session_replication_role=replica; delete from v2_econ_state" >/dev/null
run(){ if [[ " $* " == *ledger_csv* ]]; then psql -X -qtA -d $DB "$@" -f $T < $CSV 2>&1; else psql -X -qtA -d $DB "$@" -f $T 2>&1 </dev/null; fi; }
# بدون مصالحة: إعادة منح (الخطر)
V "update empire_resources set amount=35000 where res_code='iron' and empire_id='$N'" >/dev/null
# معاينة لا تغيّر شيئًا
run -v ledger_csv=1 | grep -q "معاينة فقط"; ok "$?" 0 "المعاينة تعمل"; ok "$(V "select count(*) from v2_econ_state")" 0 "المعاينة لا تغيّر"
out=$(run -v ledger_csv=1); echo "$out" | grep -E "ledger_csv|older_than_window|iron_above_baseline|ledger_db" | tr '\n' ' ' | sed 's/^/MEASURE /'; echo
ok "$(echo "$out" | grep -c 'iron_above_baseline')" 1 "المعاينة تعرض الحالة غير المؤكدة في تقرير المراجعة"
ok "$(V "select to_regclass('public.v2_restore_review') is null")" t "المعاينة لا تُنشئ جدول المراجعة"
run -v apply=1 -v ledger_csv=1 >/dev/null
ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null and empire_id='$N'")" 1 "N (حديد > الخط الأساسي) وُسم"
ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null and empire_id='$O'")" 1 "O (أقدم من النافذة) وُسم"
ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null and empire_id='$F'")" 1 "F (دفتر خارجي رغم حديد أساسي) وُسم"
ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null and empire_id='$X'")" 0 "X (حديد 31000 > 25000 بلا دليل قوي): لا يُوسَم أبدًا بالرصيد وحده"
ok "$(V "select count(*) from v2_restore_review where empire_id='$X' and reason='iron_above_baseline' and resolved_at is null")" 1 "X سُجّل للمراجعة اليدوية"
ok "$(V "select count(*) from v2_restore_review")" 1 "المراجعة: حالة واحدة فقط (X)"
ok "$(IR $X iron)" 31000 "X لم يُمَس رصيده (لا عقوبة)"
ok "$(psql -X -q -d $DB -v mode=review -f $T 2>/dev/null | wc -l)" 2 "تصدير CSV للمراجعة: رأس + سطر"
ok "$(psql -X -qtA -d $DB -c "set role authenticated" -c "select count(*) from v2_restore_review" 2>&1 | grep -c 'permission denied')" 1 "جدول المراجعة غير مقروء للاعبين"
ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null and empire_id='$L'")" 0 "L جديد لم يستلم: لا يُوسم (يحتفظ بحقه)"
ok "$(IR $N iron)" 35000 "المصالحة لا تغيّر أي رصيد"
for e in $N $O $F; do V "select v2_settle_at('$e', now())" >/dev/null; done
ok "$(IR $N iron)" 35000 "لا إعادة منح لـN بعد المصالحة"; ok "$(IR $F iron)" 25000 "لا منح لـF رغم الاستعادة"
ok "$(IR $O iron)" 25000 "لا منح متأخر لـO"
V "select v2_settle_at('$L', now())" >/dev/null; ok "$(IR $L iron)" 35000 "L الذي لم يستلم يستلم مرة واحدة"
# idempotent
run -v apply=1 -v ledger_csv=1 >/dev/null; ok "$(V "select count(*) from v2_econ_state where starter_granted_at is not null")" 4 "تطبيق مكرر: لا تغيير (N,O,F,L؛ X غير موسوم)"
ok "$(V "select count(*) from v2_restore_review")" 1 "تطبيق مكرر لا يكرّر صف المراجعة"
# X (غير مؤكد) لا يُحرَم: يستلم الحزمة مرة واحدة عند أول تسوية ويبقى لا فقدان
V "select v2_settle_at('$X', now())" >/dev/null; ge(){ if [ "${1%.*}" -ge "$2" ] 2>/dev/null; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want >= $2)"; fi; }
ge "$(IR $X iron)" 31000 "X لم يُحرم: رصيده لم ينقص بعد التسوية"; ok "$(V "select count(*) from v2_econ_state where empire_id='$X' and starter_granted_at is not null")" 1 "X وُسم بعد استلامه فعليًا فقط (لا بدليل رصيد)"
# ما وُسم سابقًا لا يُمَسّ
V "update v2_econ_state set starter_granted_at='2020-01-01' where empire_id='$N'" >/dev/null; run -v apply=1 >/dev/null; ok "$(V "select to_char(starter_granted_at,'YYYY') from v2_econ_state where empire_id='$N'")" 2020 "وسم قائم لا يُستبدل"
# بدون تركيب الدفتر (قاعدة بلا v2_reward_ledger) تعمل المصالحة
dropdb --if-exists ${DB}b; createdb -T $SRC ${DB}b; psql -X -q -d ${DB}b -f $M0 >/dev/null 2>&1
ok "$(psql -X -qtA -d ${DB}b -f $T 2>&1 | grep -c ERROR)" 0 "المصالحة بدون دفتر مركّب تعمل"; dropdb ${DB}b; rm -f $CSV
echo "== النتيجة: نجح $pass، فشل $fail =="; [ $fail -eq 0 ]
