#!/usr/bin/env bash
# الدفعة 10: اختبار 0137 (تحسين القراءة) على PG16 محلي: صحة، عزل بين اللاعبين، تقييد التسوية، تراجع. يتطلب قاعدة v2load (يبنيها: TEMPLATE=v2b8 bash tests/v2-load.pg16.sh).
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2b10perf
V(){ psql -X -qtA -d $DB -c "$1"; }; pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
dropdb --if-exists $DB 2>/dev/null; createdb -T v2load $DB || exit 2
as(){ echo "begin; select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-$(printf %012d $1)',true); set local role authenticated; $2; commit;"; }
Q(){ psql -X -qtA -d $DB -c "$(as $1 "$2")" | grep -v '^$' | tail -1; }
# 1) تراجع ثم إعادة التطبيق
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/rollback/rollback_0137.sql >/dev/null 2>&1; ok $? 0 "تراجع 0137"
ok "$(V "select count(*) from pg_proc where proname='v2_snapshot' and prosrc like '%snapshot_settle_min_s%'")" 0 "التراجع أزال التقييد"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f supabase/migrations/0137_v2_batch10_read_perf.sql >/dev/null 2>&1; ok $? 0 "إعادة تطبيق 0137"
# 2) عزل: كل لاعب يرى دولته فقط
E5=$(V "select id from empires where user_id='00000000-0000-0000-0000-000000000005'"); E6=$(V "select id from empires where user_id='00000000-0000-0000-0000-000000000006'")
ok "$(Q 5 "select v2_snapshot()->'empire'->>'id'")" "$E5" "لقطة اللاعب 5 لدولته"
ok "$(Q 6 "select v2_snapshot()->'empire'->>'id'")" "$E6" "لقطة اللاعب 6 لدولته (لا تسرب بين اللاعبين)"
ok "$(Q 5 "select v2_targets()::text like '%$E5%'")" f "الأهداف لا تتضمن الدولة نفسها"
ok "$(Q 5 "select jsonb_array_length(v2_targets())<=200")" t "حد الأهداف 200"
ok "$(Q 5 "select (select count(*) from jsonb_array_elements(v2_targets()) x where x->>'id' in (select id::text from empires where server_id<>(select server_id from empires where id='$E5')))")" 0 "لا أهداف من سيرفر آخر"
# 3) تقييد التسوية: لقطتان متتاليتان — الثانية لا تكتب
V "update empire_state set last_settled_at=now()-interval '10 seconds' where empire_id='$E5'" >/dev/null
Q 5 "select v2_snapshot()" >/dev/null; T1=$(V "select last_settled_at from empire_state where empire_id='$E5'"); sleep 0.3; Q 5 "select v2_snapshot()" >/dev/null; T2=$(V "select last_settled_at from empire_state where empire_id='$E5'")
ok "$T1" "$T2" "اللقطة الثانية خلال 3 ثوان لا تسوّي (لا كتابة)"
ok "$(V "select (now()-'$T1'::timestamptz)<interval '2 seconds'")" t "الأولى سوّت عند تقادم آخر تسوية"
# 4) عملية تغيّر الرصيد تسوّي بنفسها: صرف مشروع/بناء لا يسبب رصيدًا سالبًا
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا أرصدة سالبة"
# 5) anon محجوب
ok "$(V "select has_function_privilege('anon','public.v2_snapshot()','execute') or has_function_privilege('anon','public.v2_targets()','execute')")" f "anon لا ينفّذ"
dropdb $DB; echo "v2-batch10-perf: pass=$pass fail=$fail"; [ $fail = 0 ]
