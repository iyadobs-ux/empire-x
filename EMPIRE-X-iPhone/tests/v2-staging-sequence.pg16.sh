#!/usr/bin/env bash
# تسلسل Staging المعتمد (الدفعة 13): 0128,0129,0131..0138 (بدون 0130) أمام v2t (≈0126 + 0127)، تراجع عكسي، إعادة تطبيق، بصمة الدوال متطابقة؛
# ثم تطبيق 0130 لاحقًا بلا تعارض وتراجعه؛ واختبار نسخة احتياطية قابلة للاستعادة (bak_b12). محلي فقط.
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2stgseq
LIST="128 129 131 132 133 134 135 136 137 138"; REV=$(echo $LIST | tr ' ' '\n' | tac | tr '\n' ' ')
P(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f "$1" >/dev/null 2>&1; }
Q(){ psql -X -qtA -d $DB -c "$1" | grep -v '^$' | tail -1; }
FP(){ Q "select md5(string_agg(oid::regprocedure::text||md5(prosrc),',' order by oid::regprocedure::text)) from pg_proc where pronamespace='public'::regnamespace"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T v2t $DB; fail=0
for f in 0011_admin_ops 0013_admin_business; do psql -X -q -d $DB -f supabase/migrations/$f.sql >/dev/null 2>&1; done
for n in 127; do P supabase/migrations/0${n}_*.sql || { echo "FAIL apply 0$n"; fail=1; }; done
# نسخة احتياطية قبل الترحيلات + التحقق من مطابقتها
psql -X -q -d $DB -c "create schema bak_b12; create table bak_b12.building_defs as select * from public.building_defs; create table bak_b12.game_settings as select * from public.game_settings;" >/dev/null 2>&1
[ "$(Q 'select (select count(*) from bak_b12.building_defs)=(select count(*) from public.building_defs) and (select count(*) from bak_b12.game_settings)=(select count(*) from public.game_settings)')" = t ] || { echo "FAIL backup mismatch"; fail=1; }
G0=$(Q "select g_out::text from building_defs where code='lumberyard'")
for n in $LIST; do P supabase/migrations/0${n}_*.sql || { echo "FAIL apply 0$n"; fail=1; }; done; A=$(FP); echo "forward(no 0130) fp=$A"
[ "$(Q "select g_out::text from building_defs where code='lumberyard'")" = "$G0" ] || { echo "FAIL 0130 effect leaked"; fail=1; }
for n in $REV; do P supabase/rollback/rollback_0$n.sql || { echo "FAIL rollback 0$n"; fail=1; }; done
for n in $LIST; do P supabase/migrations/0${n}_*.sql || { echo "FAIL reapply 0$n"; fail=1; }; done; B=$(FP)
[ "$A" = "$B" ] || { echo "FAIL بصمة الدوال بعد التراجع+إعادة التطبيق مختلفة"; fail=1; }
# 0130 لاحقًا بلا تعارض
P supabase/migrations/0130_*.sql || { echo "FAIL apply 0130 later"; fail=1; }
[ "$(Q "select g_out::text from building_defs where code='lumberyard'")" = "1.19" ] || { echo "FAIL 0130 not effective"; fail=1; }
P supabase/rollback/rollback_0130.sql || { echo "FAIL rollback 0130"; fail=1; }
[ "$(Q "select g_out::text from building_defs where code='lumberyard'")" = "$G0" ] || { echo "FAIL 0130 rollback"; fail=1; }
# الاستعادة من النسخة الاحتياطية تعيد القيم
psql -X -q -d $DB -c "update building_defs d set g_out=b.g_out from bak_b12.building_defs b where b.code=d.code" >/dev/null 2>&1
[ "$(Q "select count(*) from building_defs d join bak_b12.building_defs b using(code) where d.g_out is distinct from b.g_out")" = 0 ] || { echo "FAIL restore"; fail=1; }
dropdb $DB; [ $fail = 0 ] && echo "v2-staging-sequence: PASS" || echo "v2-staging-sequence: FAIL"; exit $fail
