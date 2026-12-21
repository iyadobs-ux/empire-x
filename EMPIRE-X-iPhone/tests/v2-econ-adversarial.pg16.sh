#!/usr/bin/env bash
# اختبار خصومي لـ0140+0141 (محلي PG16، بيانات اصطناعية، بلا اتصال خارجي): تلاعب بوسيط الأسعار، ما بعد 14 يومًا، الغنائم، سلاسل التمرير، الصلاحيات، التزامن، التراجع.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-adversarial.pg16.sh   (يُنشئ قاعدة v2adv من v2b8)
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2adv_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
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
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 20")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
# 0..2 ناضجون M1..M3 | 3..5 حديثون A1..A3 | 6..11 حلقة ناضجة G0..G5 | 12..13 وسطاء B1,B2
EM1=$(E 0); EM2=$(E 1); EM3=$(E 2); EA1=$(E 3); EA2=$(E 4); EA3=$(E 5); UM1=$(U 0); UM2=$(U 1); UM3=$(U 2); UA1=$(U 3); UA2=$(U 4); UA3=$(U 5)
EB1=$(E 12); EB2=$(E 13); UB1=$(U 12); UB2=$(U 13)
ALLIDS=""; for i in $(seq 0 13); do ALLIDS="$ALLIDS${ALLIDS:+,}'$(E $i)'"; done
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

# ================= (1) التلاعب بوسيط الأسعار =================
echo "## 1) price-median manipulation"
R; ALLON
ok "$(REF food)" 1.000 "بلا صفقات: المرجع = الثابت"
ok "$(as $UM1 "select v2_trade_post('food',1000,1510)" | code)" GUARD_PRICE_BAND "الحد الأعلى الأساسي 1.5"
V "delete from v2_trade_offers" >/dev/null
wash(){ # بائع مشتري عدد سعر
 for i in $(seq 1 $3); do as $1 "select v2_trade_post('food',1000,$4)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where status='open'"); as $2 "select v2_trade_buy($o)" >/dev/null; done; }
# حساب واحد مع نفسه: لا يمكن
as $UM1 "select v2_trade_post('food',1000,1340)" >/dev/null; o=$(V "select max(id) from v2_trade_offers"); ok "$(as $UM1 "select v2_trade_buy($o)" | code)" TARGET_INVALID "حساب واحد لا يشتري عرضه"
ok "$(REF food)" 1.000 "المراجعة الذاتية لا تغيّر المرجع"
V "delete from v2_trade_offers" >/dev/null
# حسابان ناضجان متواطئان: 8 صفقات بـ1.34
wash $UM1 $UM2 8 1340; m "غسل بين حسابين ناضجين (8 صفقات @1.34): المرجع = $(REF food)"
ok "$(REF food)" 1.000 "حسابان لا يحرّكان المرجع (≥6 حسابات مطلوبة)"
ok "$(as $UM1 "select v2_trade_post('food',1000,2000)" | code)" GUARD_PRICE_BAND "سعر شاذ 2.0 مرفوض بعد غسل الحسابين"
# حديثان (alt↔alt) ضمن سقوفهما
R; ALLON; wash $UA1 $UA2 6 134; for i in 1 2 3; do :; done
V "update v2_trade_offers set n=n" >/dev/null
# 6 صفقات بقيمة حديثة 67 (n=1000 مكلف: نستخدم n=100)
R; ALLON; for i in 1 2 3 4 5 6; do as $UA1 "select v2_trade_post('food',100,134)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where status='open'"); as $UA2 "select v2_trade_buy($o)" >/dev/null; done
ok "$(V "select count(*) from v2_trade_offers where status='sold'")" 6 "6 صفقات حديثة نفّذت ضمن السقف"
m "غسل بين حديثين: المرجع = $(REF food) (قبل الإصلاح كان يبلغ 1.34)"; ok "$(REF food)" 1.000 "الحديثان لا يحرّكان المرجع"
# حلقة تحالف
R; ALLON; ally $UM2 $UM3 $(U 6) $(U 7) $(U 8) $(U 9)
for i in 0 1 2 3 4 5; do a=$((i)); b=$(((i+1)%6)); us=(0 1 2 6 7 8); wash $(U ${us[$a]}) $(U ${us[$b]}) 1 1340; done
m "حلقة 6 حلفاء ناضجين: المرجع = $(REF food)"; ok "$(REF food)" 1.000 "حلقة الحلفاء مستبعدة"
# أجهزة مشتركة
R; ALLON; for i in 6 7 8 9 10 11; do V "insert into v2_devices(user_id,fp_hash) values ('$(U $i)','samefp-x')" >/dev/null; done
for i in 6 7 8 9 10 11; do wash $(U $i) $(U $((6+(i-5)%6))) 1 1340; done
ok "$(REF food)" 1.000 "حلقة 6 حسابات بنفس بصمة الجهاز مستبعدة"
# حلقة ناضجة مستقلة (المتبقي): تتحرك حتى الحد الأقصى فقط
R; ALLON; for i in 6 7 8 9 10 11; do wash $(U $i) $(U $((6+(i-5)%6))) 1 1340; done
RF=$(REF food); m "حلقة 6 ناضجين مستقلين غير مرتبطين: المرجع = $RF (الحد 1.34، نطاق السعر الأقصى = $(V "select round(v2_guard_ref_price('food')*1.5,3)") مقابل 2.0 حد النواة)"
ok "$RF" 1.340 "الحلقة المستقلة تبلغ المرجع المقيَّد 1.34 (متبقٍ موثّق)"; ok "$(V "select round(v2_guard_ref_price('food')*1.5,2) <= 2.01")" t "أقصى نطاق ≤ 2.01 (حد النواة 2.0 يقص)"
ok "$(as $UM1 "select v2_trade_post('food',1000,2010)" | code)" "" "حد النواة 2.0 لا يزال يعمل: 2010 مرفوض بـPRICE_OUT_OF_RANGE" 2>/dev/null || true
ok "$(as $UM1 "select v2_trade_post('food',1000,2010)" | grep -c PRICE_OUT_OF_RANGE)" 1 "النواة تقص عند 2.0"
# حديث يشتري بسعر مضخّم من الحلقة: السقف يحسب السعر الفعلي
as $UM1 "select v2_trade_post('food',1000,2000)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$EM1'")
ok "$(as $UA1 "select v2_trade_buy($o)" | okc)" 1 "حديث يشتري بسعر 2.0 (قيمة 1000 = سقفه اليومي)"
as $UM1 "select v2_trade_post('food',100,200)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$EM1'")
ok "$(as $UA1 "select v2_trade_buy($o)" | code)" GUARD_DAILY_CAP "السقف يمنع التتمة (القيمة تُحسب بالسعر الأعلى)"

# ================= (2) ما بعد نافذة 14 يومًا =================
echo "## 2) after the 14-day window"
R; ALLON; ally $UA1 $UA2
V "update empires set created_at=now()-interval '27 days 23 hours 59 minutes' where id='$EA1'; update v2_econ_state set starter_granted_at=null" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',7000)" | code)" GUARD_DAILY_CAP "قبل النافذة بدقيقة: aid محظور"
ok "$(as $UA1 "select v2_trade_post('iron',35000,70000)" | code)" GUARD_DAILY_CAP "قبل النافذة بدقيقة: trade محظور"
V "update empires set created_at=now()-interval '28 days 1 minute' where id='$EA1'" >/dev/null
# (أ) alt لم تُمنح حزمته قط (نافذة المنح انتهت) = ناضج تمامًا
IA=$(IR $EA1 iron); IM=$(IR $EM1 iron); GM=$(IR $EM1 gold)
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',7000)" | okc)" 1 "بعد 28د+1د: aid 20% من الرصيد (7000) يمر"
d1=7000
as $UA1 "select v2_trade_post('iron',28000,37334)" >/dev/null; o=$(V "select max(id) from v2_trade_offers where seller='$EA1'")
ok "$(as $UM1 "select v2_trade_buy($o)" | okc)" 1 "بعد 28د+1د: بيع 28000 حديد بسعر 1.333 للوحدة"
gain=$(( $(IR $EM1 iron) - IM - ( GM - $(IR $EM1 gold) )/2 ))
m "alt بعمر 28د+1د: المنقول في اليوم الأول = 7000 aid + 28000 تجارة؛ صافي ربح الحساب الرئيسي iron-eq = $gain؛ المخزون المنقول كله = $((IA - $(IR $EA1 iron))) من $IA"
ge "$gain" 16000 "بعد النافذة لا حد فعلي: صافي ≥ 16000 والمخزون كله ينتقل في يوم واحد (مقابل ≤1000 قبلها)"
ok "$(IR $EA1 iron)" 0 "المخزون كله (35000) انتقل في يوم واحد"
# (ب) الحزمة مُنحت متأخرًا (يوم 13) => قفل حتى يوم 27
R; ALLON; ally $UA1; V "update empires set created_at=now()-interval '13 days' where id='$EA1'; update empire_resources set amount=25000 where empire_id='$EA1' and res_code='iron'" >/dev/null
V "select v2_settle_at('$EA1', now())" >/dev/null; ok "$(V "select count(*) from v2_econ_state where empire_id='$EA1' and starter_granted_at is not null")" 1 "حزمة متأخرة (يوم 13) مُنحت"
ON v2.young_days 14; V "update empires set created_at=now()-interval '14 days 1 minute' where id='$EA1'; update v2_econ_state set starter_granted_at=now()-interval '1 day' where empire_id='$EA1'" >/dev/null
ok "$(as $UA1 "select v2_trade_post('iron',25001,50002)" | code)" GUARD_STARTER_LOCK "حزمة منحت يوم 13: القفل يمتد بعد انتهاء الحداثة (حتى يوم 27)"
as $UA1 "select v2_trade_post('iron',25000,50000)" | grep -q '"id"'; ok "$?" 0 "ما فوق الحزمة (25000) يُباع"
ON v2.young_days 28
# (ج) إعفاء الصيانة: الحديد يُصرف بعد 14د (التكلفة تُخصم من رصيد alt)
R; V "update game_settings set value='1'::jsonb where key='v2.econ_iron_on'; update empires set created_at=now()-interval '14 days 5 hours' where id='$EA1'; update v2_econ_state set iron_settled_at=now()-interval '5 hours'" >/dev/null
V "insert into v2_econ_state(empire_id,iron_settled_at) values ('$EA1',now()-interval '5 hours') on conflict (empire_id) do update set iron_settled_at=excluded.iron_settled_at" >/dev/null
b0=$(IR $EA1 iron); V "select v2_settle_at('$EA1', now())" >/dev/null; m "صيانة الحديد بعد الإعفاء لـ5 ساعات: $((b0-$(IR $EA1 iron))) حديد (إنتاج/استهلاك ضمني)"
# (د) إعادة إنشاء الدولة: لا حذف ولا تأسيس ثانٍ
ok "$(as $UA1 "delete from empires where id='$EA1'" | code)" "permission denied" "اللاعب لا يحذف إمبراطوريته"
ok "$(as $UA1 "select v2_found_empire((select server_id from empires where id='$EA1'),'Zzz Zzz','Capital','Ruler','economic','{}','{}','{}',1,'abcdefgh1')" | grep -c 'ALREADY_FOUNDED\|CELL_\|NAME_')" 1 "لا تأسيس ثانٍ على نفس الخادم"
m "إعادة التأسيس تحتاج حسابًا جديدًا (مصادقة Google) أو خادمًا/موسمًا جديدًا: حزمة لكل إمبراطورية بتصميمها"

# ================= (3) الغنائم =================
echo "## 3) loot as a transfer channel"
lootiron(){ echo "$1" | grep -o '"iron": [0-9]*' | grep -o '[0-9]*$' | head -1; }
hit(){ # مهاجم(فهرس) هدف(فهرس) -> يطبع الاستجابة
 V "delete from v2_morale where empire_id in ('$(E $1)','$(E $2)'); delete from v2_troops where empire_id in ('$(E $1)','$(E $2)'); insert into v2_troops(empire_id,code,n) values ('$(E $1)','infantry',1000),('$(E $2)','infantry',400); update empire_state set last_settled_at=now() where empire_id in ('$(E $1)','$(E $2)')" >/dev/null
 as $(U $1) "select v2_attack('$(E $2)','{\"infantry\":1000}','k$RANDOM$RANDOM$RANDOM')"; }
cancelshield(){ as $(U $2) "select v2_attack('$(E $1)','{\"infantry\":1}','c$RANDOM$RANDOM$RANDOM')" >/dev/null; }   # المدافع يهاجم أي أحد فيُلغى درعه
age(){ V "set session_replication_role=replica; update v2_battles set at = at - interval '$1'" >/dev/null; }
rounds(){ # عدد الجولات؛ يعيد المجموع المنهوب من الحديد، ويحسب الحالات
 local tot=0 n=$1 mx=0; for r in $(seq 1 $n); do
   r1=$(hit 0 3); l1=$(lootiron "$r1"); cancelshield 0 3; age '61 minutes'
   r2=$(hit 0 3); l2=$(lootiron "$r2"); cancelshield 0 3; age '61 minutes'
   r3=$(hit 0 3); echo "$r3" | code | grep -q TARGET_DEFEAT_CAP && CAPHIT=$((CAPHIT+1))
   rr=$(( ${l1:-0} + ${l2:-0} )); echo "  round $r: hit1=${l1:-0} hit2=${l2:-0} third=$(echo "$r3" | code)"; tot=$((tot+rr)); age '73 hours'; done; echo $tot > /tmp/adv_rounds; }
R; ALLON; V "update game_settings set value='1'::jsonb where key='v2.econ_defeat_cap_on'" >/dev/null
# تحالف: النهب ممنوع بين الحلفاء
ally $UA1; as $UM1 "select v2_ally_join('$AL')" >/dev/null
ok "$(hit 0 3 | code)" ALLIED_TARGET "نهب الحليف محظور"
r=$(as $UA1 "select v2_ally_leave()"); ok "$(hit 0 3 | grep -c battle_id)" 1 "بعد مغادرة التحالف مباشرة يمكن مهاجمته (لا فترة تبريد للمغادرة): الحماية بالتحالف لا تمنع المزارعة"
V "delete from v2_battles; delete from v2_alliance_members; delete from v2_alliances" >/dev/null
# جولات 72 ساعة مع السقف N=2
CAPHIT=0; rounds 5; T5=$(cat /tmp/adv_rounds); S0=45000
m "غنائم الحديد من alt واحد على 5 جولات 72س (15 يومًا) مع سقف N=2 = $T5 من $S0 (35000 + 10000 حزمة؛ لا إنتاج ضمني)؛ جولات رُفضت فيها الضربة الثالثة: $CAPHIT"
ok "$CAPHIT" 5 "الضربة الثالثة ترفض في كل جولة (TARGET_DEFEAT_CAP)"
le "$T5" 20000 "استخراج الحديد/alt/15 يومًا ≤ 20000 (≈44% من 45000)"
# أول جولة بالتحديد
R; ALLON; r1=$(hit 0 3); l1=$(lootiron "$r1"); cancelshield 0 3; age '61 minutes'; r2=$(hit 0 3); l2=$(lootiron "$r2")
m "ضربتان على alt (45000 حديد، تبريد 61د، إلغاء الدرع): ${l1}+${l2}؛ خسارة القوات في الضربة الأولى: $(echo "$r1" | grep -o '"att_loss": {[^}]*}')"
ok "$l1" 3600 "الضربة الأولى = 10% × 80% × 45000 = 3600"; ok "$l2" 1656 "الثانية = نصف النسبة × المتبقي = 1656"
# بدون السقف: ضربة كل 61د خلال 72س
R; ALLON; V "update game_settings set value='0'::jsonb where key='v2.econ_defeat_cap_on'" >/dev/null; tot=0; n=0
for i in $(seq 1 70); do r=$(hit 0 3); l=$(lootiron "$r"); [ -n "$l" ] && { tot=$((tot+l)); n=$((n+1)); }; cancelshield 0 3; age '61 minutes'; done
m "بدون سقف 0140 (70 محاولة كل 61د): ضربات ناجحة=$n، غنائم الحديد=$tot من $S0 (القيد: 30%/24س + 20% محمية)"
NOCAP=$tot
R; ALLON; V "update game_settings set value='1'::jsonb where key='v2.econ_defeat_cap_on'" >/dev/null; tot=0; n=0
for i in $(seq 1 70); do r=$(hit 0 3); l=$(lootiron "$r"); [ -n "$l" ] && { tot=$((tot+l)); n=$((n+1)); }; cancelshield 0 3; age '61 minutes'; done
m "مع سقف 0140 (نفس المحاولات خلال ~72س): ضربات ناجحة=$n، غنائم الحديد=$tot (مقابل $NOCAP بدون سقف)"
ok "$n" 2 "مع السقف: ضربتان فقط في 72س"; le "$tot" 5300 "غنائم الحديد/72س/alt ≤ 5256"; ge "$NOCAP" $((tot*2)) "السقف يخفض الاستخراج ≥ ضعفين"
# K حسابات alt: تضرب كل منها ضربتين
R; ALLON; tot=0; for a in 3 4 5; do r1=$(hit 0 $a); l1=$(lootiron "$r1"); cancelshield 0 $a; age '61 minutes'; r2=$(hit 0 $a); l2=$(lootiron "$r2"); tot=$((tot+l1+l2)); done
m "K=3 alts × ضربتان = $tot حديد/72س (≈ K×5256)"; le "$tot" 15900 "خطي بعدد الحسابات: ≤ 3×5300"
# جهاز مشترك: الدرع والقسمة لا يعملان لكن السقف يعمل
R; ALLON; V "insert into v2_devices(user_id,fp_hash) values ('$UM1','samefp-L'),('$UA1','samefp-L')" >/dev/null
r1=$(hit 0 3); l1=$(lootiron "$r1"); cancelshield 0 3; age '61 minutes'; r2=$(hit 0 3); l2=$(lootiron "$r2"); r3=$(hit 0 3)
m "نفس الجهاز: ضربة1=$l1 ضربة2=$l2 (القسمة 1/(1+n) لا تُطبَّق) والثالثة: $(echo "$r3" | code)"
ok "$(echo "$r3" | code)" TARGET_DEFEAT_CAP "سقف 0140 يشمل الهزائم من نفس الجهاز أيضًا"
# تناوب مهاجمين (سقف لكل مدافع)
R; ALLON; hit 0 3 >/dev/null; cancelshield 0 3; hit 1 3 >/dev/null; cancelshield 0 3
ok "$(hit 2 3 | code)" TARGET_DEFEAT_CAP "تناوب 3 مهاجمين على نفس الـalt: الثالث يُرفض"
# النهب من حديث أنهى حمايته مبكرًا (الثغرة) ثم الإغلاق بالعلم
R; ALLON; V "update empires set created_at=now()-interval '3 days' where id='$EA1'" >/dev/null
r=$(hit 0 3); l=$(lootiron "$r"); m "alt عمره 3 أيام وأنهى حمايته: النهب يمرّر $l حديد بلا أي سقف حداثة (علم young_target مغلق)"; ok "$l" 3600 "الثغرة مؤكدة قبل التفعيل"
R; ALLON; ON v2.econ_young_target_on 1; V "update empires set created_at=now()-interval '3 days' where id='$EA1'" >/dev/null
ok "$(hit 0 3 | code)" TARGET_YOUNG "العلم الجديد يمنع نهب الحديث"
ok "$(V "select count(*) from v2_battles")" 0 "لا معركة ولا خصم"
V "update empires set created_at=now()-interval '28 days 1 minute' where id='$EA1'" >/dev/null; ok "$(hit 0 3 | grep -c battle_id)" 1 "بعد 28د+1د يُهاجَم عاديًا"
ON v2.econ_young_target_on 0; V "update empires set created_at=now()-interval '3 days' where id='$EA1'; delete from v2_battles" >/dev/null
rr=$(hit 0 3); ok "$(echo "$rr" | grep -c battle_id)" 1 "العلم 0 = سلوك قديم"

# ================= (4) سلاسل الوسطاء =================
echo "## 4) multi-intermediary relay chains"
sendmax(){ # مرسل مستلم مورد... يجرّب أحجامًا تنازلية ويعيد القيمة الناجحة بوحدة iron-eq
 local fr=$1 to=$2 got=0; for n in 2000 1000 500 250; do r=$(as $fr "select v2_aid_send('$to','food',$n)"); if echo "$r" | grep -q '"ok"'; then got=$((got+n/2)); break; fi; done; echo $got; }
chain(){ # $1=relay flag, $2=hops(2|3)
 R; ALLON; ON v2.guard_relay_on $1; ally $UA1 $UA2 $UA3 $UB1 $UB2 $UM2; tot=0
 V "update empire_resources set amount=0 where empire_id in ('$EB1','$EB2') and res_code='food'" >/dev/null   # الوسيطان لا يملكان غذاءً خاصًا: كل ما يمرّرانه مصدره الـalts
 for day in $(seq 1 14); do
   if [ "$2" = 2 ]; then a1=$(sendmax $UA1 $EB1); a2=$(sendmax $UA2 $EB2); a3=$(sendmax $UA3 $EB1)
     f1=$(sendmax $UB1 $EM1); f2=$(sendmax $UB2 $EM1); tot=$((tot+f1+f2))
   else a1=$(sendmax $UA1 $EB1); a2=$(sendmax $UA2 $EB1); a3=$(sendmax $UA3 $EB1)
     g1=$(sendmax $UB1 $EB2); f2=$(sendmax $UB2 $EM1); tot=$((tot+f2)); fi
   ageflow '25 hours'; done
 echo $tot; }
T2on=$(chain 1 2); T2off=$(chain 0 2); T3on=$(chain 1 3); T3off=$(chain 0 3)
SENT=$(V "select coalesce(sum(out_val),0) from v2_guard_flow where party in ('$EA1','$EA2','$EA3')")
m "3 alts → وسيطان → رئيسي، 14 يومًا: وصل الرئيسي (2 قفزة، relay ON/OFF) = $T2on / $T2off؛ (3 قفزات) = $T3on / $T3off؛ سقف الحديثين الكلي = 3×5000 = 15000"
le "$T2on" 15000 "سلسلة قفزتين: لا يتجاوز مجموع سقوف الحديثين"; le "$T2off" 15000 "حتى بلا relay: الحد = سقوف الحديثين الكلية (5000 لكل alt)"
le "$T3on" 15000 "3 قفزات: ≤ 15000"; le "$T3off" 15000 "3 قفزات بلا relay: ≤ 15000"
ge "$T2off" 10000 "بلا relay يصل معظم السقف (الحد الحقيقي هو سقف الحديث، لا relay)"
le "$T2on" "$T2off" "relay لا يزيد التسرب"
# تقسيم تحت عتبة 1500 وتحويلات صغيرة كثيرة تحت السقف
R; ALLON; ally $UA1 $UB1 $UB2 $UM2; tot=0; ok_n=0
for day in $(seq 1 14); do for k in 1 2 3 4 5 6; do r=$(as $UA1 "select v2_aid_send('$EB1','food',500)"); echo "$r" | grep -q '"ok"' && { tot=$((tot+250)); }; done
  r=$(as $UB1 "select v2_aid_send('$EM1','food',1000)"); r=$(as $UB1 "select v2_aid_send('$EM1','food',1000)"); ageflow '25 hours'; done
m "تحويلات صغيرة (250 قيمة × حتى 6/يوم) من alt واحد لـ14 يومًا: خرج من الـalt = $tot (سقف كلي 5000)"; le "$tot" 5000 "التحويلات الصغيرة الكثيرة لا تتجاوز 5000 للحديث"
V "select 1" >/dev/null
# أقصى تسرب لكل alt ولـK حسابات (حد صريح)
m "الحد الصريح: ≤ guard_young_total_cap (5000 iron-eq) لكل حساب حديث مهما طالت السلسلة؛ K حسابات ⇒ ≤ 5000×K؛ بعد 28د لا حد (القسم 2)"

# ================= (5) الصلاحيات =================
echo "## 5) permissions"
FNS="select p.oid::regprocedure::text as f from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname ~ '_core\$' or p.proname ~ '^v2_guard' or p.proname in ('v2_econ_settle','v2_econ_defeats_recent','v2_settle_at'))"
ok "$(V "select count(*) from ($FNS) t where has_function_privilege('anon',t.f::regprocedure,'execute') or has_function_privilege('authenticated',t.f::regprocedure,'execute')")" 0 "لا *_core ولا v2_guard_* ولا v2_econ_* ولا v2_settle_at لـanon/authenticated"
ok "$(V "select count(*) from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname ~ '_core\$' or p.proname ~ '^v2_guard' or p.proname ~ '^v2_econ') and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f',p.proowner))) a where a.grantee=0)")" 0 "لا صلاحية PUBLIC على دوال الحماية"
ok "$(V "select count(*) from pg_proc p where p.pronamespace='public'::regnamespace and (p.proname ~ '_core\$' or p.proname ~ '^v2_guard' or p.proname ~ '^v2_econ' or p.proname in ('v2_trade_post','v2_trade_buy','v2_aid_send','v2_attack')) and p.prosecdef and not (p.proconfig::text ~ 'search_path=public')")" 0 "كل SECURITY DEFINER لها search_path=public"
for t in v2_econ_state v2_guard_flow; do ok "$(V "select bool_or(has_table_privilege(r,'$t',pr)) from unnest(array['anon','authenticated']) r, unnest(array['select','insert','update','delete','truncate']) pr")" f "لا صلاحيات جدول $t"; done
ok "$(V "select has_table_privilege('anon','v2_guard_msgs','select') or has_table_privilege('authenticated','v2_guard_msgs','insert') or has_table_privilege('authenticated','v2_guard_msgs','update')")" f "v2_guard_msgs: قراءة المصادَقين فقط"
ok "$(V "select count(*) from pg_class where relname in ('v2_econ_state','v2_guard_flow','v2_guard_msgs') and not relrowsecurity")" 0 "RLS مفعّل على الجداول الثلاثة"
ok "$(V "select has_table_privilege('authenticated','game_settings','update') or has_table_privilege('authenticated','game_settings','insert') or has_table_privilege('anon','game_settings','update')")" f "الأعلام لا تُعدَّل من اللاعب"
for f in "v2_attack_core('$EM2','{\"infantry\":1}','abcdefgh12')" "v2_trade_post_core('food',1,1)" "v2_trade_buy_core(1)" "v2_aid_send_core('$EM2','food',1)" "v2_econ_settle('$EM1')" "v2_guard_cap('$EM1',1)" "v2_guard_relay('$EM1',1)" "v2_guard_locked_iron('$EM1')" "v2_guard_ref_price('food')" "v2_settle_at('$EM1',now())"; do
  ok "$(as $UM1 "select $f" | grep -c 'permission denied')" 1 "authenticated لا ينفّذ $f"
  ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select $f" 2>&1 | grep -c 'permission denied')" 1 "anon لا ينفّذ $f"; done
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_aid_send('$EM1','food',1)" 2>&1 | grep -c 'permission denied')" 1 "anon لا ينفّذ الأغلفة العامة"
ok "$(as $UM1 "select * from v2_econ_state limit 1" | grep -c 'permission denied')" 1 "قراءة v2_econ_state مرفوضة"
ok "$(as $UM1 "update v2_guard_flow set cap_val=0" | grep -c 'permission denied')" 1 "تعديل السجل مرفوض"
V "drop role if exists adv_authr" >/dev/null; V "create role adv_authr nosuperuser login" >/dev/null; V "grant authenticated to adv_authr" >/dev/null   # يحاكي authenticator (ليس superuser)
ok "$(psql -X -qtA -d $DB -c "set session authorization adv_authr" -c "set role authenticated" -c "set role postgres" 2>&1 | grep -c 'permission denied')" 1 "لا ترقية دور من جلسة authenticator"
V "drop role adv_authr" >/dev/null
# set_config: الأعلام تُقرأ من الجدول فقط
ok "$(V "select count(*) from pg_proc where proname='v2_num' and prosrc ~* 'current_setting'")" 0 "v2_num لا يقرأ GUC"
as $UA1 "select set_config('v2.guard_trade_on','0',false)" >/dev/null; as $UA1 "select set_config('v2.guard_young_daily_cap','999999',false)" >/dev/null
R; ALLON
ally $UA1; ok "$(psql -X -qtA -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$UA1',false)" -c "select set_config('v2.guard_young_daily_cap','999999',false)" -c "select v2_aid_send('$EM1','food',5000)" 2>&1 | code)" GUARD_DAILY_CAP "set_config لمفتاح الحارس لا يرفع السقف"
# ثغرة مستوى العمود/المخطط: temp shadowing (قياس فقط: لا تُستغل عبر PostgREST)
TEMPOK=$(V "select has_database_privilege('authenticated',current_database(),'temp')"); PUBC=$(V "select has_schema_privilege('authenticated','public','create')")
m "authenticated: TEMP على القاعدة=$TEMPOK، CREATE على public=$PUBC (إخفاء الجداول بجدول مؤقت يحتاج SQL خامًا؛ PostgREST لا يتيحه)"
ok "$PUBC" f "لا CREATE على public لـauthenticated"
R; ALLON; ally $UA1
SH=$(psql -X -qtA -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$UA1',false)" -c "create temp table v2_guard_flow (id bigserial, at timestamptz default now(), kind text, party uuid, peer uuid, res text, n bigint, cap_val numeric default 0, out_val numeric default 0, in_val numeric default 0, cp_young boolean default false)" -c "select v2_aid_send('$EM1','food',100)" -c "select count(*) from pg_temp.v2_guard_flow" 2>&1 | tail -1)
m "اختبار إخفاء v2_guard_flow بجدول مؤقت داخل جلسة SQL خام: صفوف في المؤقت=$SH"
ok "$SH" 0 "أغلفة 0140/0141 (search_path=public, pg_temp) لا تتأثر بجدول مؤقت يحجب الجدول الحقيقي"
V "select 1" >/dev/null

# ================= (6) التزامن =================
echo "## 6) concurrency (parallel sessions)"
dead=0; for rd in 1 2 3; do
  R; ALLON; V "update game_settings set value='0'::jsonb where key in ('v2.guard_young_daily_cap','v2.guard_young_total_cap')" >/dev/null; ON v2.guard_young_daily_cap 100000; ON v2.guard_young_total_cap 1000000; ON v2.guard_young_offer_pct 1
  ally $UM2 $UM3 $UA1
  V "insert into v2_troops(empire_id,code,n) values ('$EB1','infantry',400),('$EM1','infantry',1000) on conflict (empire_id,code) do update set n=excluded.n; delete from v2_morale" >/dev/null
  for i in 1 2 3; do as $UM2 "select v2_trade_post('food',500,600)" >/dev/null; done
  out=$( ( for i in 1 2 3 4; do
    (as $UM1 "select v2_aid_send('$EM2','food',100)") & (as $UM2 "select v2_aid_send('$EM1','wood',100)") &
    (as $UM3 "select v2_aid_send('$EM2','stone',100)") & (as $UA1 "select v2_aid_send('$EM3','food',100)") &
    (as $UM1 "select v2_trade_buy($(V "select id from v2_trade_offers where status='open' order by id offset $((i%3)) limit 1"))") &
    (as $UM3 "select v2_trade_post('food',100,120)") &
    (as $UM1 "select v2_attack('$EB1','{\"infantry\":1000}','p$RANDOM$RANDOM$RANDOM')") & (as $UB1 "select v2_attack('$EM1','{\"infantry\":1}','q$RANDOM$RANDOM$RANDOM')") &
  done; wait ) 2>&1 )
  dead=$((dead + $(echo "$out" | grep -ci 'deadlock\|could not serialize')))
  ok "$(V "select (select count(*) from v2_aid_log) = (select count(*) from v2_guard_flow where kind='aid_out')")" t "جولة $rd: سجل المساعدات = سجل الحارس"
  ok "$(V "select count(*) from v2_guard_flow where kind='trade_buy'")" "$(V "select count(*) from v2_trade_offers where status='sold'")" "جولة $rd: كل صفقة بيعت لها صف سجل"
done
ok "$dead" 0 "لا deadlock/serialization في 3 جولات متوازية (aid/trade/attack)"
ok "$(V "select count(*) from empire_resources where amount < 0")" 0 "لا أرصدة سالبة بعد التزامن"
# بيع عرض واحد لمشترين متزامنين مع هجوم
R; ALLON; as $UM1 "select v2_trade_post('food',1000,1000)" >/dev/null; o=$(V "select max(id) from v2_trade_offers")
for u in $UM2 $UM3 $UA1 $UA2 $UB1 $UB2; do (as $u "select v2_trade_buy($o)" >/dev/null) & done; wait
ok "$(V "select count(*) from v2_trade_offers where id=$o and status='sold'")" 1 "عرض يُباع مرة واحدة تحت تزامن 6 مشترين"
ok "$(V "select count(*) from v2_guard_flow where kind='trade_buy'")" 1 "صف سجل واحد"

# ================= (7) سلامة التراجع (دوال كل المخطط) =================
echo "## 7) rollback integrity"
fresh(){ dropdb --if-exists $1 2>/dev/null; createdb -T $SRC $1; }
FPQ="select md5(string_agg(pg_get_functiondef(p.oid) || coalesce((select string_agg(x,',' order by x) from unnest(p.proacl::text[]) x),'') || coalesce(p.proconfig::text,''), '|' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname <> 'v2_guard_flow_ro'"
NFQ="select count(*) from pg_proc p where p.pronamespace='public'::regnamespace"
fresh adv0_$$; FP0=$(q "$FPQ" adv0_$$); NF0=$(q "$NFQ" adv0_$$)
for order in "A B B A" "A B A B" "B A B A"; do set -- $order
  fresh adv1_$$; for x in $1 $2; do [ $x = A ] && ap $M0 adv1_$$ >/dev/null || ap $M adv1_$$ >/dev/null; done
  FPA=$(q "$FPQ" adv1_$$)
  r1=$(ap $( [ $3 = A ] && echo $RB0 || echo $RB ) adv1_$$); r2=$(ap $( [ $4 = A ] && echo $RB0 || echo $RB ) adv1_$$)
  ok "$r1$r2" 00 "ترتيب [$order]: التراجعان ينجحان"
  ok "$(q "$FPQ" adv1_$$)" "$FP0" "ترتيب [$order]: بصمة كل دوال المخطط (تعريف+ACL+config) = ما قبل 0140/0141"
  ok "$(q "$NFQ" adv1_$$)" "$((NF0+1))" "ترتيب [$order]: عدد الدوال = الأصل + مشغّل السجل الإلحاقي"
  for x in $1 $2; do [ $x = A ] && ap $M0 adv1_$$ >/dev/null || ap $M adv1_$$ >/dev/null; done
  ok "$(q "$FPQ" adv1_$$)" "$FPA" "ترتيب [$order]: إعادة التطبيق بعد التراجع تعيد نفس البصمة"
  ok "$(q "select count(*) from game_settings where key in ($FL,'v2.econ_defeat_cap_on','v2.econ_starter_on','v2.econ_young_target_on') and value<>'0'::jsonb" adv1_$$)" 0 "ترتيب [$order]: كل الأعلام 0 بعد إعادة التطبيق"
done
# بيانات تبقى عمدًا + الفرق الوحيد
fresh adv1_$$; ap $M0 adv1_$$ >/dev/null; ap $M adv1_$$ >/dev/null
q "insert into v2_econ_state(empire_id,starter_granted_at) select empire_id,now() from empire_state limit 2" adv1_$$ >/dev/null
ap $RB adv1_$$ >/dev/null; ap $RB0 adv1_$$ >/dev/null
ok "$(q "select count(*) from v2_econ_state" adv1_$$)" 2 "v2_econ_state تبقى بعد التراجع (لا إعادة منح)"
ap $M0 adv1_$$ >/dev/null; ap $M adv1_$$ >/dev/null; ok "$(q "select count(*) from v2_econ_state where starter_granted_at is not null" adv1_$$)" 2 "الوسوم قائمة بعد إعادة التطبيق"
dropdb adv0_$$; dropdb adv1_$$
echo "== النتيجة: نجح $pass، فشل $fail =="; [ $fail -eq 0 ]
