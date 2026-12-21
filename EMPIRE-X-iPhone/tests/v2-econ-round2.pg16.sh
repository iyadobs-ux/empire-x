#!/usr/bin/env bash
# الجولة 2 (الدفعة 13): تبريد الحلفاء السابقين، تلاعب الوسيط بحلقات >6، إلغاء العروض المفتوحة عند التفعيل، TARGET_YOUNG. محلي PG16، بيانات اصطناعية.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-round2.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2r2_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
le(){ if [ "${1%.*}" -le "$2" ] 2>/dev/null; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want <= $2)"; fi; }
ge(){ if [ "${1%.*}" -ge "$2" ] 2>/dev/null; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want >= $2)"; fi; }
m(){ echo "MEASURE $*"; }
q(){ psql -X -qtA -d ${2:-$DB} -c "$1" 2>&1 | tail -1; }
V(){ q "$1" $DB; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
code(){ grep -o '\(GUARD_[A-Z_]*\|TARGET_[A-Z_]*\|ALLIED_TARGET\|COOLDOWN\|AID_LIMIT\|NOT_ALLIES\|permission denied\)' | head -1; }
okc(){ grep -c '"ok"\|"id"\|battle_id'; }
M0=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; M=supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql; RB=supabase/rollback/rollback_0141.sql; RB0=supabase/rollback/rollback_0140.sql
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d ${2:-$DB} -f $1 >/dev/null 2>&1; echo $?; }
FL="'v2.guard_trade_on','v2.guard_aid_on','v2.guard_price_on','v2.guard_relay_on','v2.guard_starter_lock_on'"
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source $SRC"; exit 1; }
ok "$(ap $M0)" 0 "تطبيق 0140"; ok "$(ap $M)" 0 "تطبيق 0141"
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 42")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
# 0..2 ناضجون M1..M3 | 3..5 حديثون A1..A3 | 6..11 حلقة ناضجة G0..G5 | 12..13 وسطاء B1,B2
EM1=$(E 0); EM2=$(E 1); EM3=$(E 2); EA1=$(E 3); EA2=$(E 4); EA3=$(E 5); UM1=$(U 0); UM2=$(U 1); UM3=$(U 2); UA1=$(U 3); UA2=$(U 4); UA3=$(U 5)
EB1=$(E 12); EB2=$(E 13); UB1=$(U 12); UB2=$(U 13)
ALLIDS=""; for i in $(seq 0 39); do ALLIDS="$ALLIDS${ALLIDS:+,}'$(E $i)'"; done
ALLON(){ V "update game_settings set value='1'::jsonb where key in ($FL,'v2.econ_defeat_cap_on','v2.econ_starter_on')" >/dev/null; }
# R: مشهد نظيف. الناضجون عمرهم 30 يومًا؛ الحديثون الآن؛ الحماية منتهية للجميع؛ لا تحالفات.
R(){ V "set session_replication_role=replica; delete from v2_guard_flow; delete from v2_trade_offers; delete from v2_aid_log; delete from v2_econ_state; delete from v2_battles; delete from v2_alliance_members; delete from v2_alliances; delete from v2_devices; delete from v2_troops;
 update empires set created_at=now()-interval '30 days' where id in ($ALLIDS); update empires set created_at=now() where id in ('$EA1','$EA2','$EA3');
 update empire_state set protection_state='ended', last_settled_at=now() where empire_id in ($ALLIDS);
 update empire_resources set amount=60000 where empire_id in ($ALLIDS) and res_code in ('food','wood','stone'); update empire_resources set amount=35000 where empire_id in ('$EA1','$EA2','$EA3') and res_code='iron'; update empire_resources set amount=60000 where empire_id in ($ALLIDS) and res_code='iron' and empire_id not in ('$EA1','$EA2','$EA3'); update empire_resources set amount=100000 where empire_id in ($ALLIDS) and res_code='gold';
 update game_settings set value='0'::jsonb where key in ($FL,'v2.econ_defeat_cap_on','v2.econ_starter_on','v2.econ_young_target_on','v2.econ_iron_on')" >/dev/null; }
ON(){ V "update game_settings set value='$2'::jsonb where key='$1'" >/dev/null; }
ally(){ as $UM1 "select v2_ally_create('X$RANDOM$RANDOM','Y$((RANDOM%90+10))')" >/dev/null; AL=$(V "select alliance_id from v2_alliance_members where empire_id='$EM1'"); for u in "$@"; do as $u "select v2_ally_join('$AL')" >/dev/null; done; }
ageflow(){ V "set session_replication_role=replica; update v2_guard_flow set at = at - interval '$1'; update v2_aid_log set at = at - interval '$1'" >/dev/null; }
IR(){ V "select floor(amount) from empire_resources where empire_id='$1' and res_code='$2'"; }
REF(){ V "select round(v2_guard_ref_price('$1'),3)"; }
CD(){ ON v2.guard_ally_cooldown_on 1; }
hit(){ V "delete from v2_morale where empire_id in ('$(E $1)','$(E $2)'); delete from v2_troops where empire_id in ('$(E $1)','$(E $2)'); insert into v2_troops(empire_id,code,n) values ('$(E $1)','infantry',1000),('$(E $2)','infantry',400); update empire_state set last_settled_at=now() where empire_id in ('$(E $1)','$(E $2)')" >/dev/null
 as $(U $1) "select v2_attack('$(E $2)','{\"infantry\":1000}','${3:-k$RANDOM$RANDOM$RANDOM}')"; }
cancelshield(){ as $(U $2) "select v2_attack('$(E $1)','{\"infantry\":1}','c$RANDOM$RANDOM$RANDOM')" >/dev/null; }
agehist(){ V "set session_replication_role=replica; update v2_ally_history set left_at = left_at - interval '$1', joined_at = joined_at - interval '$1'; update v2_alliance_members set joined_at = joined_at - interval '$1'" >/dev/null; }
bat(){ V "select count(*) from v2_battles"; }
newally(){ as $1 "select v2_ally_create('X$RANDOM$RANDOM','Y$((RANDOM%90+10))')" >/dev/null; V "select alliance_id from v2_alliance_members where empire_id='$2'"; }

echo "## A) تبريد الحلفاء السابقين 72س"
R; ALLON; V "delete from v2_ally_history" >/dev/null
ok "$(V "select count(*) from game_settings where key in ('v2.guard_ally_cooldown_on','v2.guard_ally_cooldown_h') and value in ('0'::jsonb,'72'::jsonb)")" 2 "العلم 0 والساعات 72 افتراضيًا"
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null
as $UM1 "select v2_ally_leave()" >/dev/null
ok "$(V "select count(*) from v2_ally_history where empire_id='$EM1'")" 0 "العلم مغلق: المغادرة لا تُسجَّل (بلا أثر جانبي)"
ok "$(hit 0 3 | grep -c battle_id)" 1 "العلم مغلق: لا تبريد (السلوك السابق)"
cancelshield 0 3; V "delete from v2_battles" >/dev/null
as $UA1 "select v2_ally_leave()" >/dev/null; CD; AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null; as $UM1 "select v2_ally_leave()" >/dev/null
ok "$(V "select count(*) from v2_ally_history where empire_id='$EM1'")" 1 "العلم مفعّل: المغادرة تُسجَّل"
ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "العلم مفعّل: الهجوم على حليف سابق مرفوض"; ok "$(bat)" 0 "لا معركة ولا خصم قوات"
ok "$(V "select count(*) from game_settings where key='v2.guard_ally_cooldown_h'")" 1 "ساعات التبريد قابلة للضبط"
agehist '71 hours'; HH=$(hit 0 3); ok "$(echo "$HH" | code)" GUARD_ALLY_COOLDOWN "بعد 71س: ما زال محظورًا"
agehist '2 hours'; ok "$(hit 0 3 | grep -c battle_id)" 1 "بعد 73س: مسموح"
ok "$(hit 0 4 | grep -c battle_id)" 1 "غير الحليف السابق (A2) غير متأثر"
# تكرار الاستجابة (idem) لا يُرفض بسبب تبريد طرأ بعدها
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
r=$(hit 0 4 replaykey-0001); ok "$(echo "$r" | grep -c battle_id)" 1 "هجوم قبل أي تحالف"
AL=$(newally $UM1 $EM1); as $UA2 "select v2_ally_join('$AL')" >/dev/null; as $UM1 "select v2_ally_leave()" >/dev/null
ok "$(as $UM1 "select v2_attack('$EA2','{\"infantry\":1000}','replaykey-0001')" | grep -c battle_id)" 1 "إعادة نفس المفتاح تعيد الاستجابة المخزّنة رغم التبريد"
ok "$(hit 0 4 | code)" GUARD_ALLY_COOLDOWN "مفتاح جديد على نفس الهدف مرفوض"
# حواف الانضمام المتكرر
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null
as $UM1 "select v2_ally_leave()" >/dev/null; as $UM1 "select v2_ally_join('$AL')" >/dev/null
ok "$(V "select count(*) from v2_alliance_members where alliance_id='$AL'")" 2 "إعادة الانضمام للتحالف نفسه"
ok "$(hit 0 3 | code | grep -c 'ALLIED_TARGET\|GUARD_ALLY_COOLDOWN')" 1 "أعضاء حاليون معًا: مرفوض (حليف)"; ok "$(bat)" 0 "لا معركة"
as $UM1 "select v2_ally_leave()" >/dev/null
ok "$(V "select count(*) from v2_ally_history where empire_id='$EM1'")" 2 "صفّان في السجل بعد مغادرتين"
ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "الخروج الثاني يعيد التبريد"
agehist '73 hours'; ok "$(hit 0 3 | grep -c battle_id)" 1 "بعد 73س من كل الخروجات: مسموح"
# انضمام لتحالف آخر لا يلغي التبريد
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null; as $UM1 "select v2_ally_leave()" >/dev/null
AL2=$(newally $UM1 $EM1); ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "الانضمام لتحالف جديد لا يمسح التبريد"
# المستهدف هو من غادر (تماثل)
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null; as $UA1 "select v2_ally_leave()" >/dev/null
ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "الهدف غادر للتو: مهاجمته مرفوضة (تماثل)"
# حل التحالف (حذف جماعي) وحذف إمبراطورية
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null; V "delete from v2_alliances where id='$AL'" >/dev/null
ok "$(V "select count(*) from v2_ally_history where alliance_id='$AL'")" 2 "حلّ التحالف يسجّل الجميع"; ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "بعد حلّ التحالف: تبريد"
AL=$(newally $UM2 $EM2); as $UA3 "select v2_ally_join('$AL')" >/dev/null
ok "$(psql -X -qtA -d $DB -c "insert into v2_ally_history (empire_id, alliance_id, joined_at) values (gen_random_uuid(), gen_random_uuid(), now())" 2>&1 | grep -c ERROR)" 0 "السجل بلا FK: لا يتعطل حذف الإمبراطوريات/التحالفات"
# صلاحيات
ok "$(as $UM1 "select count(*) from v2_ally_history" | code)" "permission denied" "اللاعب لا يقرأ السجل"
ok "$(as $UM1 "select v2_ally_cooldown('$EM1','$EA1')" | code)" "permission denied" "اللاعب لا ينفّذ v2_ally_cooldown"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_ally_cooldown('$EM1','$EA1')" 2>&1 | grep -c 'permission denied')" 1 "anon لا ينفّذها"
# تزامن: 6 مغادرات متوازية لنفس العضو => صف واحد
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null
for i in 1 2 3 4 5 6; do (as $UA1 "select v2_ally_leave()" >/tmp/r2_l$i) & done; wait
ok "$(cat /tmp/r2_l[1-6] | grep -c '"ok"')" 1 "مغادرة ناجحة واحدة"; ok "$(V "select count(*) from v2_ally_history where empire_id='$EA1'")" 1 "صف سجل واحد رغم 6 مغادرات متوازية"
# تزامن: هجوم (مفتاح جديد) + مغادرة معًا => بعدها التبريد ساري دائمًا ولا تلف حالة
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null; as $UM1 "select v2_ally_leave()" >/dev/null
for i in $(seq 1 6); do (as $UM1 "select v2_attack('$EA1','{\"infantry\":10}','par-$i-$RANDOM$RANDOM')" >/tmp/r2_a$i) & done; wait
ok "$(cat /tmp/r2_a[1-6] | grep -c 'GUARD_ALLY_COOLDOWN')" 6 "6 هجمات متوازية كلها مرفوضة"; ok "$(bat)" 0 "لا معارك"
R; ALLON; CD; V "delete from v2_ally_history" >/dev/null
AL=$(newally $UM1 $EM1); as $UA1 "select v2_ally_join('$AL')" >/dev/null
( as $UM1 "select v2_ally_leave()" >/tmp/r2_x1 ) & ( hit 0 3 par-race-0001 >/tmp/r2_x2 ) & wait
r2=$(cat /tmp/r2_x2 | code); ok "$(V "select count(*) from v2_ally_history where empire_id='$EM1'")" 1 "سباق مغادرة/هجوم: سجل واحد"
ok "$(hit 0 3 | code)" GUARD_ALLY_COOLDOWN "بعد السباق التبريد ساري ($r2 للهجوم المتوازي)"

echo "## B) تلاعب الوسيط بحلقات أكبر من 6"
# حلقة k حسابات ناضجة مستقلة (فهارس 6..6+k-1)؛ كل حساب يبيع tpa مرات لتاليه بالسعر p لكل 1000
ring(){ local k=$1 tpa=$2 p=$3 base=${4:-6}; for t in $(seq 1 $tpa); do for i in $(seq 0 $((k-1))); do a=$((base+i)); b=$((base+(i+1+t-1)%k)); [ $a -eq $b ] && b=$((base+(i+1)%k)); as $(U $a) "select v2_trade_post('food',1000,$p)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$(E $a)' and status='open'"); as $(U $b) "select v2_trade_buy($o)" >/dev/null; done; done; }
organic(){ for i in 0 1 2 3 4 5 6 7; do a=$((24+2*i)); b=$((25+2*i)); as $(U $a) "select v2_trade_post('food',1000,1000)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$(E $a)' and status='open'"); as $(U $b) "select v2_trade_buy($o)" >/dev/null; done; }
declare -A REFNOCAP REFCAP
for k in 7 10 20; do
  for cap in 2 1000; do
    R; ALLON; ON v2.guard_price_party_cap $cap; ring $k 3 1500
    REF_=$(REF food); [ $cap = 2 ] && REFCAP[$k]=$REF_ || REFNOCAP[$k]=$REF_
    m "حلقة $k ناضجين مستقلين بلا تجارة عضوية، سعر 1.5: المرجع=$REF_ (سقف عيّنات/حساب=$cap) | أقصى سعر مسموح للجميع=$(V "select round(v2_guard_ref_price('food')*1.5,3)")"
  done
  ok "${REFCAP[$k]}" 1.340 "حلقة $k: المرجع يتوقف عند الحد المقيَّد 1.34 (لا أكثر)"
done
# حلقة تخفيض (سعر 0.67)
R; ALLON; ring 10 3 670; RL=$(REF food); m "حلقة 10 تخفض: المرجع=$RL (الحد الأدنى 0.75)"; ok "$RL" 0.750 "التخفيض مقيَّد عند 0.75"
# حركة مرور عضوية (8 صفقات @1.0 من 16 حسابًا) ثم حلقات صغيرة: المرجع الناتج مع/بدون سقف التأثير
for k in 2 4 7 10; do
  for cap in 2 1000; do
    R; ALLON; ON v2.guard_price_party_cap $cap; organic; ring $k 4 1500 6
    RF_=$(REF food); m "عضوي 8 @1.0 + حلقة $k (4 صفقات/حساب @1.5) سقف=$cap => المرجع=$RF_"
    eval "RES_${k}_$cap=$RF_"
  done
done
ok "$RES_2_2" 1.000 "حلقة 2 + عضوي: لا تأثير (سقف التأثير)"; ok "$(echo "$RES_4_2 <= 1.250" | bc -l)" 1 "حلقة 4 مع السقف ≤ 1.25 (المتوسط بين العضوي والمتلاعَب)"
ok "$(echo "$RES_4_1000 > $RES_4_2" | bc -l)" 1 "السقف يخفض تأثير حلقة 4 مقارنةً بلا سقف ($RES_4_1000 → $RES_4_2)"
ok "$(echo "$RES_7_2 >= 1.25" | bc -l)" 1 "حلقة 7 تتجاوز نصف العيّنات: متبقٍ موثّق ($RES_7_2)"
# متحالفون / نفس الجهاز: 20 حسابًا
R; ALLON; AL=$(newally $(U 6) $(E 6)); for i in $(seq 7 25); do as $(U $i) "select v2_ally_join('$AL')" >/dev/null; done; ring 20 2 1500; ok "$(REF food)" 1.000 "حلقة 20 في تحالف واحد مستبعدة"
R; ALLON; for i in $(seq 6 25); do V "insert into v2_devices(user_id,fp_hash) values ('$(U $i)','samefp-20')" >/dev/null; done; ring 20 2 1500; ok "$(REF food)" 1.000 "حلقة 20 بنفس الجهاز مستبعدة"
# حلقة بين تحالفين عبر الحدود (غير متحالفة) = مستقلة: المتبقي نفسه
R; ALLON; A1=$(newally $(U 6) $(E 6)); for i in 7 8 9 10 11; do as $(U $i) "select v2_ally_join('$A1')" >/dev/null; done
A2=$(newally $(U 12) $(E 12)); for i in 13 14 15 16 17; do as $(U $i) "select v2_ally_join('$A2')" >/dev/null; done
for i in 0 1 2 3 4 5; do a=$((6+i)); b=$((12+i)); as $(U $a) "select v2_trade_post('food',1000,1500)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$(E $a)' and status='open'"); as $(U $b) "select v2_trade_buy($o)" >/dev/null
  as $(U $b) "select v2_trade_post('food',1000,1500)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$(E $b)' and status='open'"); as $(U $a) "select v2_trade_buy($o)" >/dev/null; done
m "تحالفان × 6 يتبادلان عبر الحدود: المرجع=$(REF food)"; ok "$(REF food)" 1.340 "تحالفان متقابلان يعدّان مستقلين (متبقٍ موثّق، ≤1.34)"
ok "$(V "select round(v2_guard_ref_price('food')*1.5,2)<=2.01")" t "الأقصى النظري للنطاق 2.01 = حد النواة 2.0 (لا قدرة جديدة)"

echo "## C) إلغاء العروض المفتوحة عند التفعيل (إدارة فقط)"
sums(){ V "select string_agg(res||'='||t, ',' order by res) from (select res_code res, sum(amount)+coalesce((select sum(n) from v2_trade_offers where status='open' and res=res_code),0) t from empire_resources where res_code in ('food','wood','stone','iron') group by res_code) z"; }
gsum(){ V "select sum(amount) from empire_resources where res_code='gold'"; }
freeze(){ V "update empire_state set last_settled_at = now() + interval '2 days'" >/dev/null; }
R; V "set session_replication_role=replica; update game_settings set value='0'::jsonb where key in ($FL)" >/dev/null; freeze
for i in 3 4; do as $(U $i) "select v2_trade_post('food',500,500)" >/dev/null; as $(U $i) "select v2_trade_post('iron',1000,2000)" >/dev/null; done
for i in 0 1; do as $(U $i) "select v2_trade_post('wood',700,840)" >/dev/null; as $(U $i) "select v2_trade_post('stone',300,450)" >/dev/null; done
ok "$(V "select count(*) from v2_trade_offers where status='open'")" 8 "8 عروض مفتوحة قبل التفعيل (4 حديثة + 4 ناضجة)"
ok "$(as $UM1 "select v2_econ_cancel_open_offers('all',true)" | code)" "permission denied" "authenticated لا ينفّذ الإجراء"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_econ_cancel_open_offers('all',true)" 2>&1 | grep -c 'permission denied')" 1 "anon لا ينفّذه"
ok "$(psql -X -qtA -d $DB -c "set role service_role" -c "select (v2_econ_cancel_open_offers('young',false))->>'candidates'" 2>&1 | tail -1)" 4 "service_role: معاينة = 4 مرشحًا (بلا تعديل)"
ok "$(V "select count(*) from v2_trade_offers where status='open'")" 8 "المعاينة لا تعدّل"
S0=$(sums); G0=$(gsum); B3=$(IR $EA1 food); m "قبل (المخزون+الضمان): $S0 | ذهب=$G0"
r=$(psql -X -qtA -d $DB -c "set role service_role" -c "select v2_econ_cancel_open_offers('young',true)" 2>&1 | tail -1); m "نتيجة young: $r"
ok "$(V "select count(*) from v2_trade_offers where status='cancelled'")" 4 "4 عروض حديثة أُلغيت"; ok "$(V "select count(*) from v2_trade_offers where status='open'")" 4 "4 عروض ناضجة بقيت"
ok "$(sums)" "$S0" "مجاميع الموارد (مخزون+ضمان) لم تتغير: لا فقدان ولا تكرار"; ok "$(gsum)" "$G0" "الذهب لم يتغير"
ok "$(IR $EA1 food)" "$((B3+500))" "البائع استرد 500 بالضبط"
ok "$(V "select count(*) from v2_guard_flow where kind='admin_cancel'")" 4 "4 قيود تدقيق"
r=$(psql -X -qtA -d $DB -c "set role service_role" -c "select (v2_econ_cancel_open_offers('young',true))->>'cancelled'" 2>&1 | tail -1); ok "$r" 0 "إعادة التشغيل: لا شيء يُلغى (idempotent)"
ok "$(sums)" "$S0" "المجاميع ثابتة بعد التكرار"
psql -X -qtA -d $DB -c "set role service_role" -c "select v2_econ_cancel_open_offers('all',true)" >/dev/null 2>&1
ok "$(V "select count(*) from v2_trade_offers where status='open'")" 0 "all: لا عروض مفتوحة"; ok "$(sums)" "$S0" "المجاميع ثابتة بعد all"
# ضمان البائع عند سقف المخزن: يعود كاملًا (فوق السقف مؤقتًا)
R; freeze; as $UA1 "select v2_trade_post('food',500,500)" >/dev/null; V "update empire_resources set amount=v2_cap('$EA1','food') where empire_id='$EA1' and res_code='food'" >/dev/null
C0=$(IR $EA1 food); psql -X -qtA -d $DB -c "set role service_role" -c "select v2_econ_cancel_open_offers('young',true)" >/dev/null 2>&1
ok "$(IR $EA1 food)" "$((C0+500))" "مخزن ممتلئ: الضمان يعود كاملًا (لا فقد بسقف المخزن)"
V "update empire_state set last_settled_at = now() - interval '1 hour' where empire_id='$EA1'; select v2_settle_at('$EA1', now())" >/dev/null; m "بعد تسوية لاحقة: food=$(IR $EA1 food) (cap=$(V "select v2_cap('$EA1','food')"))"
# تزامن مع مشترٍ يحمل قفل العرض: الإجراء ينتظر ثم يتخطى المباع
R; freeze; for i in 1 2 3 4 5 6; do as $UA1 "select v2_trade_post('food',100,100)" >/dev/null; done
V "update empire_resources set amount=500000 where res_code='gold' and empire_id in ('$EM1','$EM2','$EM3')" >/dev/null
S0=$(sums); G0=$(gsum); X=$(V "select min(id) from v2_trade_offers where status='open'")
( psql -X -qtA -d $DB -c "begin" -c "set local role authenticated" -c "select set_config('request.jwt.claim.sub','$UM1',true)" -c "select v2_trade_buy($X)" -c "select pg_sleep(2)" -c "commit" >/tmp/r2_buy 2>&1 ) &
sleep 0.7; psql -X -qtA -d $DB -c "set role service_role" -c "select v2_econ_cancel_open_offers('young',true)" >/tmp/r2_c 2>&1; wait
m "تزامن (مشترٍ يمسك العرض $X): $(tail -1 /tmp/r2_c)"
ok "$(grep -c 'skipped_already_closed": 1' /tmp/r2_c)" 1 "العرض المباع في أثناء الإجراء يُتخطّى (لم يُلغَ ولم يُسترد ضمانه)"
ok "$(V "select status from v2_trade_offers where id=$X")" sold "العرض المباع بقي مباعًا"; ok "$(V "select count(*) from v2_trade_offers where status='cancelled'")" 5 "الخمسة الأخرى أُلغيت"
ok "$(sums)" "$S0" "مجاميع الموارد ثابتة (لا فقدان/تكرار)"; ok "$(gsum)" "$G0" "الذهب ثابت"
ok "$(V "select count(*) from v2_trade_offers where status='open'")" 0 "لا معلّق"
# تزامن واسع: مشترون متوازون وإجراء معًا
R; freeze; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do as $UA1 "select v2_trade_post('food',100,100)" >/dev/null; done
V "update empire_resources set amount=500000 where res_code='gold' and empire_id in ('$EM1','$EM2','$EM3')" >/dev/null; S0=$(sums); G0=$(gsum)
for i in 1 2 3 4 5 6; do o=$(V "select id from v2_trade_offers where status='open' order by id offset $((i-1)) limit 1"); ( as $UM1 "select v2_trade_buy($o)" >/dev/null 2>&1 ) & done
psql -X -qtA -d $DB -c "set role service_role" -c "select v2_econ_cancel_open_offers('young',true)" >/tmp/r2_c 2>&1; wait
m "تزامن واسع: مباع=$(V "select count(*) from v2_trade_offers where status='sold'") ملغى=$(V "select count(*) from v2_trade_offers where status='cancelled'")"
ok "$(V "select count(*) from v2_trade_offers where status in ('sold','cancelled')")" 12 "كل عرض حُسم مرة واحدة"; ok "$(sums)" "$S0" "مجاميع الموارد ثابتة"; ok "$(gsum)" "$G0" "الذهب ثابت"

echo "## D) TARGET_YOUNG (علم young_target مفعّل)"
R; ALLON; ON v2.econ_young_target_on 1
V "update empires set created_at=now()-interval '27 days 23 hours' where id='$EA1'" >/dev/null; ok "$(hit 0 3 | code)" TARGET_YOUNG "هدف عمره 27د23س مرفوض (v2.young_days=28)"; ok "$(bat)" 0 "لا معركة"
V "update empires set created_at=now()-interval '28 days 1 minute' where id='$EA1'" >/dev/null; ok "$(hit 0 3 | grep -c battle_id)" 1 "هدف 28د+1د يُهاجَم"
R; ALLON; V "update empires set created_at=now()-interval '3 days' where id='$EA1'" >/dev/null; ok "$(hit 0 3 | grep -c battle_id)" 1 "العلم مغلق: الثغرة موجودة (السلوك السابق)"
R; ALLON; ON v2.econ_young_target_on 1; ok "$(as $UA1 "select v2_attack('$EA1','{\"infantry\":1}','self-atk-0001')" | code)" "" "(لا تحقق عن الذات هنا)" 2>/dev/null || true

echo "== النتيجة: نجح $pass، فشل $fail =="; [ $fail -eq 0 ]
