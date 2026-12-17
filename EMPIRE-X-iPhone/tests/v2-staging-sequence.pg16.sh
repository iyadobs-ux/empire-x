#!/usr/bin/env bash
# تسلسل Staging المقترح: 0127..0138 أمام v2t (≈0126)، ثم تراجع عكسي 0138→0128، ثم إعادة تطبيق 0128..0138 — بصمة الدوال يجب أن تتطابق. محلي فقط.
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2stgseq
P(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f "$1" >/dev/null 2>&1; }
FP(){ psql -X -qtA -d $DB -c "select md5(string_agg(oid::regprocedure::text||md5(prosrc),',' order by oid::regprocedure::text)) from pg_proc where pronamespace='public'::regnamespace"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T v2t $DB; fail=0
for f in 0011_admin_ops 0013_admin_business; do psql -X -q -d $DB -f supabase/migrations/$f.sql >/dev/null 2>&1; done  # يسبق 0133 كما في Staging (RBAC/التذاكر)
for n in $(seq 127 137); do P supabase/migrations/0${n}_*.sql || { echo "FAIL apply 0$n"; fail=1; }; done; A=$(FP); echo "forward ok fp=$A"
for n in $(seq 137 -1 128); do P supabase/rollback/rollback_0$n.sql || { echo "FAIL rollback 0$n"; fail=1; }; done
for n in $(seq 128 137); do P supabase/migrations/0${n}_*.sql || { echo "FAIL reapply 0$n"; fail=1; }; done; B=$(FP)
[ "$A" = "$B" ] || { echo "FAIL بصمة الدوال بعد التراجع+إعادة التطبيق مختلفة"; fail=1; }
dropdb $DB; [ $fail = 0 ] && echo "v2-staging-sequence: PASS" || echo "v2-staging-sequence: FAIL"; exit $fail
