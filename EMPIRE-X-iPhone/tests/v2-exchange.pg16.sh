#!/usr/bin/env bash
# 0128 سوق التبادل — PG16 محلي فقط
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2ex}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
read UA EA < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid limit 1")
read UB EB < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid offset 1 limit 1")
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
R(){ V "select amount from empire_resources where empire_id='$1' and res_code='$2'"; }
setr(){ V "update empire_resources set amount=$3 where empire_id='$1' and res_code='$2'" >/dev/null; }
mk(){ V "insert into buildings(empire_id,code,level) values('$1','market',$2) on conflict (empire_id,code) do update set level=$2" >/dev/null; }
V "delete from v2_exchange_log; delete from v2_exchange_day" >/dev/null
mk $EA 2; setr $EA gold 5000000; setr $EA iron 5000000; setr $EA wood 0; setr $EA stone 0
mk $EB 0; setr $EB gold 5000000
# 1 عرض السعر قبل التأكيد
q=$(as $UA "select v2_exchange_quote('gold','wood',1000)")
ok "$(echo $q | grep -o '"price": 3\(\.0*\)\?')" '"price": 3.0000' "السعر الأساسي 3"; 
ok "$(echo $q | grep -o '"cost": 3000')" '"cost": 3000' "التكلفة = 3000 ذهب"
# 2 تبادل ذهب→خشب
g0=$(R $EA gold); r=$(as $UA "select v2_exchange('gold','wood',1000,3000,'$(K)')")
ok "$(R $EA wood)" 1000 "الخشب +1000"; ok "$(echo "$g0-$(R $EA gold)"|bc)" 3000 "الذهب -3000"
# 3 حديد→حجر بنسبة 0.5
i0=$(R $EA iron); as $UA "select v2_exchange('iron','stone',1000,1600,'$(K)')" >/dev/null
ok "$(echo "d=$i0-$(R $EA iron); d>=1500 && d<=1600"|bc)" 1 "حديد→حجر ≈1.5 حديد/وحدة (السعر ارتفع قليلًا مع الطلب)"
ok "$(R $EA stone)" 1000 "الحجر +1000"
# 4 تكرار نفس المفتاح لا ينفذ مرتين
k=$(K); as $UA "select v2_exchange('gold','wood',500,2000,'$k')" >/dev/null; w=$(R $EA wood); as $UA "select v2_exchange('gold','wood',500,2000,'$k')" >/dev/null
ok "$(R $EA wood)" "$w" "idempotency: لا تنفيذ مزدوج"
# 5 اتجاهات ممنوعة (لا تبادل دائري)
for c in "wood','gold" "stone','iron" "gold','iron" "wood','stone" "gold','gold"; do
 ok "$(as $UA "select v2_exchange('$c',1000,99999,'$(K)')" | grep -o RES_INVALID)" RES_INVALID "اتجاه ممنوع $c"; done
# 6 حدود الكمية
ok "$(as $UA "select v2_exchange('gold','wood',50,99999,'$(K)')" | grep -o AMOUNT_INVALID)" AMOUNT_INVALID "أقل من الحد الأدنى"
ok "$(as $UA "select v2_exchange('gold','wood',100.5,99999,'$(K)')" | grep -o AMOUNT_INVALID)" AMOUNT_INVALID "كسور مرفوضة"
ok "$(as $UA "select v2_exchange('gold','wood',-500,99999,'$(K)')" | grep -o AMOUNT_INVALID)" AMOUNT_INVALID "كمية سالبة"
# 7 يتطلب سوقًا
ok "$(as $UB "select v2_exchange('gold','wood',1000,99999,'$(K)')" | grep -o MARKET_REQUIRED)" MARKET_REQUIRED "بلا سوق"
# 8 حماية السعر
ok "$(as $UA "select v2_exchange('gold','wood',1000,100,'$(K)')" | grep -o PRICE_CHANGED)" PRICE_CHANGED "سقف التكلفة"
# 9 نقص الموارد وعدم الخصم
setr $EA gold 100; w=$(R $EA wood)
ok "$(as $UA "select v2_exchange('gold','wood',1000,99999,'$(K)')" | grep -o INSUFFICIENT_GOLD)" INSUFFICIENT_GOLD "نقص الذهب"; ok "$(R $EA wood)" "$w" "لا تغيير عند الفشل"
# 10 الحد اليومي: سوق 2 ⇒ 60000
V "delete from v2_exchange_log" >/dev/null; setr $EA gold 50000000
ok "$(as $UA "select v2_exchange('gold','wood',10000,999999,'$(K)')" | grep -c ok)" 1 "ضمن الحد"
setr $EA wood 299990
ok "$(as $UA "select v2_exchange('gold','wood',1000,9999999,'$(K)')" | grep -o STORAGE_FULL)" "STORAGE_FULL" "حد التخزين يُرفض"
setr $EA wood 0; V "update empire_state set wh_dummy=0 where false" >/dev/null 2>&1
as $UA "select v2_exchange('gold','wood',15000,999999,'$(K)')" >/dev/null; as $UA "select v2_exchange('gold','wood',15000,999999,'$(K)')" >/dev/null
ok "$(as $UA "select v2_exchange('gold','wood',15000,999999,'$(K)')" | grep -o DAILY_LIMIT)" DAILY_LIMIT "الحد اليومي (30000×المستوى)"
# 11 السعر يرتفع مع الطلب ويبقى ≤ الأقصى
V "update v2_exchange_day set vol=100000000" >/dev/null
ok "$(V "select v2_exch_price((select server_id from empires where id='$EA'))")" "9.0000" "سقف السعر 9"
V "delete from v2_exchange_day" >/dev/null
ok "$(V "select v2_exch_price((select server_id from empires where id='$EA'))")" "3.0000" "عودة السعر الأساسي"
# 12 لا ربح دائري: أي دورة ذهب→خشب لا ترجع ذهبًا (لا مسار عكسي) والتكلفة ≥ 3 ذهب/وحدة
ok "$(V "select count(*) from v2_exchange_log where cost < amount_out*3*0.5")" 0 "لا صفقة أرخص من السعر الأدنى"
# 13 سجل + تدقيق
ok "$(V "select count(*)>0 from v2_exchange_log where empire_id='$EA'")" t "السجل مكتوب"
ok "$(V "select count(*)>0 from audit_log where action='v2.exchange'")" t "audit_log"
# 14 أمان: لا كتابة مباشرة، والسجل مرئي لصاحبه فقط
ok "$(as $UA "update v2_exchange_log set cost=0" | grep -o 'permission denied')" "permission denied" "كتابة مباشرة ممنوعة"
ok "$(as $UB "select count(*) from v2_exchange_log")" 0 "حساب آخر لا يرى سجلي"
ok "$(as $UB "select count(*) from v2_exchange_day" | grep -o 'permission denied')" "permission denied" "جدول الحجم محجوب"
# 15 تزامن: 10 طلبات متوازية بنفس المفتاح ⇒ تنفيذ واحد
setr $EA gold 50000000; setr $EA wood 0; V "delete from v2_exchange_log" >/dev/null; k=$(K)
for i in $(seq 10); do as $UA "select v2_exchange('gold','wood',1000,99999,'$k')" >/dev/null & done; wait
ok "$(V "select count(*) from v2_exchange_log where empire_id='$EA'")" 1 "تزامن بنفس المفتاح: تنفيذ واحد"
# 16 تزامن بمفاتيح مختلفة: لا تتجاوز الحد اليومي (60000 → 6 × 10000 كحد أقصى)
setr $EA wood 0; V "delete from v2_exchange_log" >/dev/null
for i in $(seq 12); do as $UA "select v2_exchange('gold','wood',10000,999999,'$(K)')" >/dev/null & done; wait
ok "$(V "select coalesce(sum(gold_equiv),0)<=60000 from v2_exchange_log where empire_id='$EA'")" t "تزامن: الحد اليومي لا يُتجاوز"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
