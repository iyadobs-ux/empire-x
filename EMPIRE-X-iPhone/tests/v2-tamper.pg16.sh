#!/usr/bin/env bash
# محاولات تلاعب (محلي PG16): كتابة مباشرة، دوال بلا هوية، استدعاء anon، تعديل موارد غيره، تكرار idempotency، تزامن — الدفعة 8
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2tm}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -d $DB -c "set role $1" -c "select set_config('request.jwt.claim.sub','$2',false)" -c "$3" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 3")
U1=${B[0]% *}; E1=${B[0]#* }; U2=${B[1]% *}; E2=${B[1]#* }
G1=$(V "select amount::bigint from empire_resources where empire_id='$E1' and res_code='gold'")
r=$(as authenticated $U1 "update empire_resources set amount=999999999 where empire_id='$E1' and res_code='gold'"); ok "$(echo "$r" | grep -c 'permission denied')" 1 "كتابة مباشرة على موارد دولتي مرفوضة"
r=$(as authenticated $U1 "update empire_resources set amount=999999999 where empire_id='$E2'"); ok "$(echo "$r" | grep -c 'permission denied')" 1 "كتابة مباشرة على موارد غيري مرفوضة"
r=$(as authenticated $U1 "insert into v2_purchases(user_id) values ('$U1')"); ok "$(echo "$r" | grep -ciE 'permission denied|violates|null value')" 1 "إدراج مشتريات مباشر مرفوض"
r=$(as anon "" "select v2_snapshot()"); ok "$(echo "$r" | grep -ciE 'permission denied|AUTH_REQUIRED')" 1 "anon لا يستدعي v2_snapshot"
r=$(as anon "" "select v2_exchange('gold','wood',100,1000000,'k1')"); ok "$(echo "$r" | grep -ciE 'permission denied|AUTH_REQUIRED')" 1 "anon لا يستدعي v2_exchange"
r=$(as authenticated $U1 "select v2_speedup('$E2',10,'x1')"); ok "$(echo "$r" | grep -ciE 'ERROR|NO_EMPIRE|not exist|permission')" 1 "تسريع لدولة غيري مرفوض/غير موجود بهذا التوقيع"
V "update empire_resources set amount=1000000 where empire_id='$E1' and res_code='gold'" >/dev/null
V "update buildings set level=3 where empire_id='$E1' and code='market'" >/dev/null; V "insert into buildings(empire_id,code,level) select '$E1','market',3 where not exists (select 1 from buildings where empire_id='$E1' and code='market')" >/dev/null
for i in 1 2 3 4 5 6 7 8; do as authenticated $U1 "select v2_exchange('gold','wood',1000,1000000,'same-key')" >/dev/null & done; wait
ok "$(V "select count(*) from v2_exchange_log where empire_id='$E1'")" 1 "8 طلبات متزامنة بنفس مفتاح idempotency ⇒ تنفيذ واحد"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do as authenticated $U1 "select v2_exchange('gold','wood',1000,1000000,'diff-$i')" >/dev/null & done; wait
ML=$(V "select coalesce(max(level),0) from buildings where empire_id='$E1' and code='market'"); LIM=$((30000*ML))
ok "$(V "select (coalesce(sum(gold_equiv),0) <= $LIM)::text from v2_exchange_log where empire_id='$E1'")" true "مفاتيح مختلفة متزامنة: مجموع الصرف ≤ الحد اليومي ($LIM)"
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا أرصدة سالبة بعد التزامن"
echo "v2-tamper: pass=$pass fail=$fail"
