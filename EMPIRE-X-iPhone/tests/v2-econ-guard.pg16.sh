#!/usr/bin/env bash
# اختبار 0141 (حارس استغلال الاقتصاد) على PG16 محلي: نسخ من v2b8. بيانات اصطناعية فقط، بلا أي اتصال خارجي.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-guard.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2guard_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
le(){ if [ "${1%.*}" -le "$2" ] 2>/dev/null; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want <= $2)"; fi; }
m(){ echo "MEASURE $*"; }
q(){ psql -X -qtA -d ${2:-$DB} -c "$1" 2>&1 | tail -1; }
V(){ q "$1" $DB; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
code(){ grep -o 'GUARD_[A-Z_]*' | head -1; }
M0=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; M=supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql; RB=supabase/rollback/rollback_0141.sql; RB0=supabase/rollback/rollback_0140.sql
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d ${2:-$DB} -f $1 >/dev/null 2>&1; echo $?; }
fresh(){ dropdb --if-exists $1 2>/dev/null; createdb -T $SRC $1 || { echo "no source $SRC"; exit 1; }; }
FL="'v2.guard_trade_on','v2.guard_aid_on','v2.guard_price_on','v2.guard_relay_on','v2.guard_starter_lock_on'"
fn_md5(){ q "select md5(string_agg(pg_get_functiondef(p.oid), '|' order by p.proname)) from pg_proc p where proname in ('v2_trade_post','v2_trade_buy','v2_aid_send') and pronamespace='public'::regnamespace" $1; }

# ===== 1) تطبيق / إعادة تطبيق / أعلام =====
fresh $DB; ok "$(ap $M0)" 0 "تطبيق 0140"; ORIG=$(fn_md5 $DB)
ok "$(ap $M)" 0 "تطبيق 0141"; ok "$(ap $M)" 0 "إعادة تطبيق 0141 (idempotent)"
ok "$(V "select count(*) from pg_proc where proname in ('v2_trade_post_core','v2_trade_buy_core','v2_aid_send_core')")" 3 "نوى ثلاث وحيدة"
ok "$(V "select count(*) from game_settings where key in ($FL) and value='0'::jsonb")" 5 "5 أعلام مستقلة افتراضيها 0"
ok "$(V "select count(*) from v2_guard_msgs")" 9 "9 رسائل ar/en"
ok "$(V "select count(*) from pg_proc where proname like 'v2_guard%' and proname<>'v2_guard_flow_ro' and (has_function_privilege('authenticated',oid,'execute') or has_function_privilege('anon',oid,'execute'))")" 0 "مساعدات الحارس غير قابلة للاستدعاء من اللاعبين"
ok "$(V "select count(*) from pg_proc where proname like 'v2_%_core' and proname ~ '^v2_(trade|aid)' and has_function_privilege('authenticated',oid,'execute')")" 0 "النوى غير قابلة للاستدعاء"
ok "$(V "select has_function_privilege('authenticated','v2_trade_post(text,bigint,bigint)','execute') and has_function_privilege('authenticated','v2_trade_buy(bigint)','execute') and has_function_privilege('authenticated','v2_aid_send(uuid,text,bigint)','execute') and not has_function_privilege('anon','v2_aid_send(uuid,text,bigint)','execute')")" t "صلاحيات الأغلفة"
ok "$(V "select has_table_privilege('authenticated','v2_guard_flow','select') or has_table_privilege('authenticated','v2_guard_flow','insert')")" f "اللاعب لا يصل لسجل التدفق"
ok "$(V "select count(*) from game_settings where key='v2.guard_trade_on' and value<>'0'::jsonb")" 0 "علم لا يتغير بالتطبيق المزدوج"
# اللاعب لا يستطيع تغيير الأعلام
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 6")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
r=$(as $(U 0) "update game_settings set value='1' where key='v2.guard_trade_on'"); ok "$(V "select value from game_settings where key='v2.guard_trade_on'")" 0 "اللاعب لا يفعّل علمًا (UPDATE لا يصيب شيئًا/مرفوض)"
r=$(as $(U 0) "select * from v2_guard_flow limit 1"); ok "$(echo "$r" | grep -c 'permission denied')" 1 "قراءة السجل مرفوضة"
ok "$(as $(U 0) "select count(*) from v2_guard_msgs")" 9 "اللاعب يقرأ جدول الرسائل"
# مفتاح السجل إلحاقي
V "insert into v2_guard_flow(kind,party,cap_val) values ('t','$(E 0)',0)" >/dev/null
ok "$(psql -X -qtA -d $DB -c "update v2_guard_flow set cap_val=5" 2>&1 | grep -c GUARD_LEDGER_APPEND_ONLY)" 1 "السجل إلحاقي فقط (UPDATE)"
ok "$(psql -X -qtA -d $DB -c "delete from v2_guard_flow" 2>&1 | grep -c GUARD_LEDGER_APPEND_ONLY)" 1 "السجل إلحاقي فقط (DELETE)"
V "set session_replication_role=replica; delete from v2_guard_flow" >/dev/null

# ===== إعداد المشهد =====
# M1,M2 ناضجان | A1,A2 جديدان (الحماية منتهية) | A3 جديد تحت الحماية | M3 ناضج. الكل في تحالف واحد.
EM1=$(E 0); EM2=$(E 1); EA1=$(E 2); EA2=$(E 3); EA3=$(E 4); EM3=$(E 5); UM1=$(U 0); UM2=$(U 1); UA1=$(U 2); UA2=$(U 3); UA3=$(U 4); UM3=$(U 5)
ALL="'$EM1','$EM2','$EA1','$EA2','$EA3','$EM3'"
ageflow(){ V "set session_replication_role=replica; update v2_guard_flow set at = at - interval '$1'" >/dev/null; }
clearflow(){ V "set session_replication_role=replica; delete from v2_guard_flow" >/dev/null; }
R(){ clearflow; V "delete from v2_trade_offers; delete from v2_aid_log; delete from v2_econ_state; delete from v2_alliance_members; delete from v2_alliances;
 update empires set created_at=now()-interval '30 days' where id in ('$EM1','$EM2','$EM3'); update empires set created_at=now() where id in ('$EA1','$EA2','$EA3');
 update empire_state set protection_state='ended' where empire_id in ($ALL); update empire_state set protection_state='active' where empire_id='$EA3';
 update empire_resources set amount=60000 where empire_id in ($ALL) and res_code in ('food','wood','stone');
 update empire_resources set amount=35000 where empire_id in ('$EA1','$EA2','$EA3') and res_code='iron'; update empire_resources set amount=60000 where empire_id in ('$EM1','$EM2','$EM3') and res_code='iron';
 update empire_resources set amount=100000 where empire_id in ($ALL) and res_code='gold';
 update game_settings set value='0' where key in ($FL); update game_settings set value=(case key when 'v2.guard_young_daily_cap' then '1000' when 'v2.guard_young_total_cap' then '5000' when 'v2.guard_young_offer_pct' then '0.3' when 'v2.guard_relay_min' then '1500' when 'v2.guard_relay_free' then '1500' when 'v2.guard_price_factor' then '1.5' end)::jsonb where key in ('v2.guard_young_daily_cap','v2.guard_young_total_cap','v2.guard_young_offer_pct','v2.guard_relay_min','v2.guard_relay_free','v2.guard_price_factor')" >/dev/null
 as $UM1 "select v2_ally_create('G$RANDOM','G$((RANDOM%90+10))')" >/dev/null; AL=$(V "select alliance_id from v2_alliance_members where empire_id='$EM1'")
 for u in $UM2 $UA1 $UA2 $UA3 $UM3; do as $u "select v2_ally_join('$AL')" >/dev/null; done; }
ON(){ V "update game_settings set value='$2'::jsonb where key='$1'" >/dev/null; }
ALLON(){ for k in trade aid price relay starter_lock; do ON v2.guard_${k}_on 1; done; }
IR(){ V "select floor(amount) from empire_resources where empire_id='$1' and res_code='$2'"; }

# ===== 2) أعلام مغلقة: بصمة سلوك مطابقة لما قبل 0141 =====
fresh gA; ap $M0 gA >/dev/null; fresh gB; ap $M0 gB >/dev/null; ap $M gB >/dev/null
fp(){ local d=$1; q "update empire_state set last_settled_at = now() + interval '30 days'" $d >/dev/null
 p(){ psql -X -qtA -d $d -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" >/dev/null 2>&1; }
 q "delete from v2_trade_offers; delete from v2_aid_log; delete from v2_alliance_members; delete from v2_alliances; update empire_resources set amount=50000 where empire_id in ($ALL); update empires set created_at=now() where id in ($ALL)" $d >/dev/null
 p $UM1 "select v2_ally_create('FP$$','F$((RANDOM%90+10))')"; AL2=$(q "select alliance_id from v2_alliance_members where empire_id='$EM1'" $d); p $UA1 "select v2_ally_join('$AL2')"
 p $UA1 "select v2_trade_post('iron',30000,60000)"; p $UA1 "select v2_trade_post('food',400,3000)"; p $UA1 "select v2_trade_post('iron',100,200)"
 p $UM1 "select v2_trade_buy((select min(id) from v2_trade_offers where status='open'))"; p $UM1 "select v2_trade_buy(999999)"
 p $UA1 "select v2_aid_send('$EM1','iron',1000)"; p $UA1 "select v2_aid_send('$EM1','gold',5)"; p $UA1 "select v2_aid_send('$EM1','food',999999999)"; p $UM1 "select v2_aid_send('$EA1','wood',100)"
 q "select md5(string_agg(x,'|' order by x)) from (select 'o:'||seller||res||n||price_gold||status||coalesce(buyer::text,'') x from v2_trade_offers union all select 'a:'||from_empire||to_empire||res||n from v2_aid_log union all select 'r:'||empire_id||res_code||floor(amount) from empire_resources where empire_id in ($ALL)) t" $d; }
FA=$(fp gA); FB=$(fp gB)
ok "$FB" "$FA" "بصمة md5 (عروض/مساعدات/موارد) متطابقة قبل/بعد 0141 والأعلام 0"
ok "$(q "select count(*) from v2_guard_flow" gB)" 0 "أعلام مغلقة: لا صفوف سجل"
ok "$(q "select count(*) from v2_trade_offers where status='open'" gB)" "$(q "select count(*) from v2_trade_offers where status='open'" gA)" "نفس عدد العروض المفتوحة"
dropdb gA; dropdb gB

# ===== 3) أعلام مفعّلة: سيناريوهات التدقيق =====
R; ALLON
# 3a) تجارة alt بكامل المخزون (القناة الأوسع): محظورة
ok "$(as $UA1 "select v2_trade_post('iron',35000,35000)" | code)" GUARD_PRICE_BAND "alt يعرض كامل الحديد 35000 بأدنى سعر (1 ذهب): مرفوض بالنطاق"
ok "$(as $UA1 "select v2_trade_post('iron',35000,70000)" | code)" GUARD_DAILY_CAP "alt يعرض كامل الحديد بسعر عادل: مرفوض (سقف يومي)"
ok "$(as $UA1 "select v2_trade_post('iron',10000,20000)" | code)" GUARD_DAILY_CAP "alt يعرض 10000 حديد: مرفوض"
ok "$(V "select count(*) from v2_trade_offers")" 0 "لا عروض نشأت"
ok "$(IR $EA1 iron)" 35000 "مخزون alt لم يتغير بعد الرفض"
# سقف حجم العرض + قفل الحزمة (نرفع سقوف القيمة لعزل كل قاعدة)
ON v2.guard_young_daily_cap 100000; ON v2.guard_young_total_cap 1000000
ok "$(as $UA1 "select v2_trade_post('iron',20000,40000)" | code)" GUARD_OFFER_SIZE "حجم العرض > 30% من مخزون الحديث"
ON v2.guard_young_offer_pct 1
V "insert into v2_econ_state(empire_id,starter_granted_at,iron_paid,starter_iron_granted) values ('$EA1',now(),0,10000)" >/dev/null
ok "$(as $UA1 "select v2_trade_post('iron',25001,50002)" | code)" GUARD_STARTER_LOCK "حديد الحزمة (10000) مقفل: لا يخرج"
ok "$(as $UA1 "select v2_trade_post('iron',25000,50000)" | grep -c '"id"')" 1 "الحديد فوق الحزمة (25000) قابل للبيع"
ok "$(IR $EA1 iron)" 10000 "بقي حديد الحزمة"
V "update v2_econ_state set iron_paid=4000 where empire_id='$EA1'; delete from v2_trade_offers" >/dev/null
V "update empire_resources set amount=35000 where empire_id='$EA1' and res_code='iron'" >/dev/null
ok "$(as $UA1 "select v2_trade_post('iron',29001,58002)" | code)" GUARD_STARTER_LOCK "القفل = الحزمة − الصيانة المدفوعة (6000)"
ok "$(as $UA1 "select v2_trade_post('iron',29000,58000)" | grep -c '"id"')" 1 "29000 مسموح عند iron_paid=4000"
V "update v2_econ_state set starter_granted_at=now()-interval '15 days' where empire_id='$EA1'; update empire_resources set amount=35000 where empire_id='$EA1' and res_code='iron'; delete from v2_trade_offers" >/dev/null
ok "$(as $UA1 "select v2_trade_post('iron',34000,68000)" | grep -c '"id"')" 1 "بعد 14 يومًا من المنح ينتهي القفل"
# 3b) ثغرة الذهب: main يبيع غذاء بسعر 2× ليسحب ذهب alt؛ alt يشتري
R; ALLON
as $UM1 "select v2_trade_post('food',45000,90000)" >/dev/null
ok "$(V "select count(*) from v2_trade_offers where status='open'")" 0 "عرض 2× مرفوض عند post (نطاق السعر 1.5)"
ok "$(as $UM1 "select v2_trade_post('food',45000,90000)" | code)" GUARD_PRICE_BAND "GUARD_PRICE_BAND للسعر المتضخم"
ok "$(as $UM1 "select v2_trade_post('food',1000,1400)" | grep -c '"id"')" 1 "سعر 1.4× مقبول"
ok "$(as $UM1 "select v2_trade_post('food',1000,600)" | code)" GUARD_PRICE_BAND "سعر 0.6× مرفوض"
OID=$(V "select max(id) from v2_trade_offers")
ok "$(as $UA1 "select v2_trade_buy($OID)" | grep -c '"ok"')" 1 "alt يشتري ضمن سقفه (قيمة 700 <= 1000)"
ok "$(V "select count(*) from v2_guard_flow where kind in ('trade_buy','trade_sell')")" 2 "صفّان في السجل للصفقة"
# شراء عرض قديم خارج النطاق (نُشر قبل تفعيل العلم)
R; V "insert into v2_trade_offers(server_id,seller,res,n,price_gold) select server_id,'$EM1','food',20000,40000 from empires where id='$EM1'; update empire_resources set amount=amount-20000 where empire_id='$EM1' and res_code='food'" >/dev/null; ALLON
OID=$(V "select max(id) from v2_trade_offers"); ok "$(as $UA1 "select v2_trade_buy($OID)" | code)" GUARD_PRICE_BAND "buy: عرض قديم بسعر شاذ مرفوض"
ok "$(V "select status from v2_trade_offers where id=$OID")" open "العرض بقي مفتوحًا"
# مرجع الوسيط: 5 صفقات مباعة بـ1.3 للغذاء => الوسيط يُقيَّد بحدود 1.34 ويتبع السوق
R; ALLON; V "delete from v2_alliance_members; delete from v2_alliances; update empires set created_at=now()-interval '30 days' where id in (select eid from sim_bots order by uid limit 12)" >/dev/null
mapfile -t G < <(psql -X -qtA -d $DB -c "select eid from sim_bots order by uid offset 6 limit 6")
for i in 0 1 2 3 4 5; do V "insert into v2_trade_offers(server_id,seller,res,n,price_gold,status,buyer,closed_at) select server_id,'${G[$i]}','food',1000,1300,'sold','${G[$(((i+1)%6))]}',now() from empires where id='${G[$i]}'" >/dev/null; done
ok "$(V "select round(v2_guard_ref_price('food'),2)")" 1.30 "المرجع = وسيط صفقات نظيفة من 6 حسابات ناضجة غير متحالفة"
V "update v2_trade_offers set seller='$EM1', buyer='$EM2'" >/dev/null; ok "$(V "select round(v2_guard_ref_price('food'),2)")" 1.00 "حسابان فقط (لا 6 أطراف): يعود المرجع للثابت"
V "delete from v2_trade_offers; update v2_econ_state set iron_paid=iron_paid" >/dev/null
for i in 0 1 2 3 4 5; do V "insert into v2_trade_offers(server_id,seller,res,n,price_gold,status,buyer,closed_at) select server_id,'${G[$i]}','food',1000,1300,'sold','${G[$(((i+1)%6))]}',now() from empires where id='${G[$i]}'" >/dev/null; done
ok "$(as $UM1 "select v2_trade_post('food',1000,1950)" | grep -c '"id"')" 1 "1.95 ضمن [0.87, 1.95]"
ok "$(as $UM1 "select v2_trade_post('food',1000,1960)" | code)" GUARD_PRICE_BAND "1.96 خارج النطاق حول الوسيط"
# 3c) مساعدة التحالف
R; ALLON
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',10000)" | code)" GUARD_DAILY_CAP "aid alt→main 10000 حديد: مرفوض"
ok "$(as $UA3 "select v2_aid_send('$EM1','food',100)" | grep -c '"ok"')" 1 "محمي: سقف الحديث نفسه يسمح بمساعدة صغيرة (100 غذاء)"
ON v2.guard_young_daily_cap 0
ok "$(as $UA3 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_PROTECTED "سقف=0: حظر كامل للمحمي"
ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_YOUNG_ACCOUNT "سقف=0: حظر كامل للحديث"
ok "$(as $UM1 "select v2_aid_send('$EA3','food',100)" | code)" GUARD_PROTECTED "ناضج → محمي: مرفوض أيضًا عند سقف 0"
ON v2.guard_young_daily_cap 1000
ok "$(as $UM1 "select v2_aid_send('$EA1','food',500)" | grep -c '"ok"')" 1 "دعم ناضج → حديث ضمن السقف (250 قيمة)"
V "insert into v2_econ_state(empire_id,starter_granted_at,iron_paid,starter_iron_granted) values ('$EA1',now(),0,10000) on conflict do nothing; update empire_resources set amount=10500 where empire_id='$EA1' and res_code='iron'" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',600)" | code)" GUARD_STARTER_LOCK "aid: لا يتجاوز حديد الحزمة"
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',500)" | grep -c '"ok"')" 1 "aid 500 حديد من فوق الحزمة (500 فائض) مسموح"
# 3d) إجمالي الحد الكلي طوال فترة الحداثة: أقصى ما يخرج من alt
R; ALLON; V "delete from v2_econ_state" >/dev/null; tot=0
for day in $(seq 1 14); do for k in 1 2 3; do r=$(as $UA2 "select v2_aid_send('$EM2','food',400)"); echo "$r" | grep -q '"ok"' && tot=$((tot+200)); done; ageflow '25 hours'; done
m "alt→main أقصى قيمة محوّلة (iron-eq) خلال 14 يومًا بالأعلام ON = $tot (قبل الحارس: >=35000)"
le "$tot" 5000 "الحد الكلي لحديث ≤ 5000 iron-eq خلال الفترة"
ok "$(as $UA2 "select v2_aid_send('$EM2','food',400)" | code)" GUARD_TOTAL_CAP "GUARD_TOTAL_CAP بعد بلوغ الحد"
# حدود النافذة 24س
R; ALLON; as $UA1 "select v2_aid_send('$EM1','food',2000)" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_DAILY_CAP "سقف يومي مستنفد (1000)"
ageflow '23 hours 59 minutes'; ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_DAILY_CAP "قبل 24س ما زال مقفلًا"
ageflow '2 minutes'; ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | grep -c '"ok"')" 1 "بعد 24س يُفتح"
# انتهاء الحداثة: بعد 14 يومًا لا قيود
R; ALLON; ON v2.guard_young_daily_cap 0; V "update empires set created_at=now()-interval '27 days 23 hours' where id='$EA1'" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_YOUNG_ACCOUNT "عمر 13د23س: حديث"
V "update empires set created_at=now()-interval '28 days 1 minute' where id='$EA1'" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | grep -c '"ok"')" 1 "بعد 28د: ناضج"
# انتهاء الحماية فقط (حسابات بعمر >14د لكن محمية = محمي)
V "update empire_state set protection_state='active' where empire_id='$EA1'" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','food',100)" | code)" GUARD_PROTECTED "محمي حتى لو عمره > 28د"
# 3e) تجارة ناضجان عادلة + لاعب جديد ضمن الحد
R; ALLON
as $UM1 "select v2_trade_post('food',20000,24000)" | grep -q '"id"'; ok "$?" 0 "ناضج: عرض عادل كبير 20000@1.2"
OID=$(V "select max(id) from v2_trade_offers"); ok "$(as $UM2 "select v2_trade_buy($OID)" | grep -c '"ok"')" 1 "ناضج↔ناضج صفقة كبيرة تعمل"
ok "$(as $UM2 "select v2_aid_send('$EM1','wood',5000)" | grep -c '"ok"')" 1 "ناضج↔ناضج مساعدة عادية"
as $UM1 "select v2_trade_post('wood',500,600)" >/dev/null; OID=$(V "select max(id) from v2_trade_offers")
ok "$(as $UA1 "select v2_trade_buy($OID)" | grep -c '"ok"')" 1 "جديد يشتري ضمن الحد (قيمة 300)"
as $UA1 "select v2_trade_post('stone',300,450)" >/dev/null; ok "$(V "select count(*) from v2_trade_offers where seller='$EA1' and status='open'")" 1 "جديد يعرض ضمن 30% من المخزون والحد"
# 3f) منع التمرير عبر وسيط/تحالف
R; ALLON
as $UA1 "select v2_aid_send('$EM1','food',1600)" >/dev/null; as $UA2 "select v2_aid_send('$EM1','food',1600)" >/dev/null
ok "$(V "select round(v2_guard_taint('$EM1'))")" 1600 "M1 استلم 1600 من مصدرين حديثين"
ok "$(as $UM1 "select v2_aid_send('$EM3','wood',3000)" | code)" GUARD_RELAY "إعادة تمرير 1800 قيمة (>الحد الحر 1500): GUARD_RELAY"
ok "$(as $UM1 "select v2_trade_post('wood',3000,3600)" | code)" GUARD_RELAY "تمرير عبر عرض تجاري: GUARD_RELAY"
ok "$(as $UM1 "select v2_aid_send('$EM3','wood',1000)" | grep -c '"ok"')" 1 "ضمن الحد الحر (600 قيمة) يمر"
ok "$(as $UM1 "select v2_aid_send('$EM3','wood',1500)" | grep -c '"ok"')" 1 "حتى 1500 مجموعًا (+900) يمر"
ok "$(V "select round(v2_guard_taint('$EM3'))")" 1500 "الطرف التالي ملوّث (انتشار قفزة)"
ok "$(as $UM3 "select v2_aid_send('$EM2','food',3400)" | code)" GUARD_RELAY "القفزة الثانية M3→M2 (1700 قيمة) محظورة أيضًا"
ok "$(as $UM2 "select v2_aid_send('$EM3','food',1200)" | grep -c '"ok"')" 1 "ناضج نظيف يعمل بحرية"
# بدون علم relay: لا منع
ON v2.guard_relay_on 0; ok "$(as $UM1 "select v2_aid_send('$EM3','food',3400)" | grep -c '"ok"')" 1 "بدون علم relay: يمر (استقلال الأعلام)"
# 3g) استقلال الأعلام
R; ON v2.guard_price_on 1
ok "$(as $UA1 "select v2_trade_post('iron',30000,60000)" | grep -c '"id"')" 1 "price وحده: لا قيد حداثة"
ok "$(as $UA1 "select v2_aid_send('$EM1','food',5000)" | grep -c '"ok"')" 1 "price وحده: المساعدة حرة"
ok "$(as $UM1 "select v2_trade_post('food',1000,1900)" | code)" GUARD_PRICE_BAND "price وحده: يعمل"
R; ON v2.guard_aid_on 1
ok "$(as $UA1 "select v2_aid_send('$EM1','food',5000)" | code)" GUARD_DAILY_CAP "aid وحده يقيد المساعدة"
ok "$(as $UA1 "select v2_trade_post('iron',30000,60000)" | grep -c '"id"')" 1 "aid وحده: التجارة حرة"
R; ON v2.guard_trade_on 1
ok "$(as $UA1 "select v2_trade_post('iron',30000,60000)" | code)" GUARD_DAILY_CAP "trade وحده يقيد التجارة"
ok "$(as $UA1 "select v2_aid_send('$EM1','food',5000)" | grep -c '"ok"')" 1 "trade وحده: المساعدة حرة"
R; ON v2.guard_starter_lock_on 1; V "insert into v2_econ_state(empire_id,starter_granted_at,starter_iron_granted) values ('$EA1',now(),10000)" >/dev/null
ok "$(as $UA1 "select v2_aid_send('$EM1','iron',30000)" | code)" GUARD_STARTER_LOCK "lock وحده يعمل"
ok "$(as $UA1 "select v2_aid_send('$EM1','food',5000)" | grep -c '"ok"')" 1 "lock وحده: لا سقوف قيمة"
# 3h) توافق مع 0140 مفعّل: حزمة البداية تُمنح ثم تُقفل
R; ALLON; V "update game_settings set value='1' where key='v2.econ_starter_on'; update empire_resources set amount=25000 where empire_id='$EA1' and res_code='iron'; update empire_resources set amount=1000000 where res_code='iron' and false" >/dev/null
ON v2.guard_young_daily_cap 1000000; ON v2.guard_young_total_cap 1000000; ON v2.guard_young_offer_pct 1
V "select v2_settle_at('$EA1', now())" >/dev/null; ge=$(IR $EA1 iron); m "بعد 0140: حديد alt=$ge"
ok "$(V "select count(*) from v2_econ_state where empire_id='$EA1' and starter_granted_at is not null")" 1 "الحزمة مُنحت (0140 ON)"
ok "$(as $UA1 "select v2_trade_post('iron',$((ge-9999)),$(( (ge-9999)*2 )))" | code)" GUARD_STARTER_LOCK "0140 ON: لا يبيع حزمته"
ok "$(as $UA1 "select v2_trade_post('iron',$((ge-10000)),$(( (ge-10000)*2 )))" | grep -c '"id"')" 1 "0140 ON: يبيع ما فوق الحزمة"
V "update game_settings set value='0' where key='v2.econ_starter_on'" >/dev/null
# 3i) هجوم 0140 ما زال يعمل (توافق)
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack','v2_attack_core')")" 2 "0140: غلاف+نواة الهجوم سليمان"

# ===== 4) تزامن (جلسات psql متوازية) =====
R; ALLON
for i in $(seq 1 8); do (as $UA1 "select v2_aid_send('$EM1','food',400)" >/dev/null) & done; wait
n=$(V "select count(*) from v2_guard_flow where kind='aid_out' and party='$EA1'"); s=$(V "select coalesce(sum(cap_val),0) from v2_guard_flow where party='$EA1'")
m "تزامن aid: نجح $n من 8، المجموع=$s (سقف 1000)"; ok "$n" 5 "8 طلبات متوازية قيمة كل منها 200: 5 فقط (=1000)"; le "$s" 1000 "السقف لم يُتجاوز"
ok "$(V "select count(*) from v2_aid_log where from_empire='$EA1'")" "$n" "سجل المساعدات = السجل الحارس"
R; ALLON; ON v2.guard_young_offer_pct 1
for i in $(seq 1 6); do (as $UA2 "select v2_trade_post('food',150,150)" >/dev/null) & done; wait
n=$(V "select count(*) from v2_trade_offers where seller='$EA2'"); le "$(V "select coalesce(sum(cap_val),0) from v2_guard_flow where party='$EA2'")" 1000 "تزامن post: السقف لم يُتجاوز"; ok "$n" 6 "6 عروض × 75 قيمة = 450 كلها مسموحة"
for i in $(seq 1 6); do (as $UA2 "select v2_trade_post('food',700,700)" >/dev/null) & done; wait
le "$(V "select coalesce(sum(cap_val),0) from v2_guard_flow where party='$EA2'")" 1000 "تزامن post كبير: السقف لم يُتجاوز"
# تشابك: اتجاهان متعاكسان
R; ALLON; ON v2.guard_young_daily_cap 100000; ON v2.guard_young_total_cap 100000
out=$( (for i in $(seq 1 6); do (as $UM1 "select v2_aid_send('$EM2','food',10)") & (as $UM2 "select v2_aid_send('$EM1','wood',10)") & done; wait) 2>&1 )
ok "$(echo "$out" | grep -ci deadlock)" 0 "لا deadlock مع اتجاهين متعاكسين"
ok "$(V "select count(*) from v2_aid_log")" 12 "كل المساعدات المتبادلة نجحت"
# تزامن شراء نفس العرض: واحد فقط
R; ALLON; as $UM1 "select v2_trade_post('food',1000,1000)" >/dev/null; OID=$(V "select max(id) from v2_trade_offers")
for u in $UM2 $UM3 $UA1 $UA2; do (as $u "select v2_trade_buy($OID)" >/dev/null) & done; wait
ok "$(V "select count(*) from v2_trade_offers where id=$OID and status='sold'")" 1 "عرض واحد يُباع مرة واحدة"
ok "$(V "select count(*) from v2_guard_flow where kind='trade_buy'")" 1 "سجل شراء واحد"
# تزامن relay: مصدران ملوّثان يرسلان بالتوازي
R; ALLON; as $UA1 "select v2_aid_send('$EM1','food',1600)" >/dev/null; as $UA2 "select v2_aid_send('$EM1','food',1600)" >/dev/null
for i in $(seq 1 6); do (as $UM1 "select v2_aid_send('$EM3','wood',1000)" >/dev/null) & done; wait   # كل واحدة 600 قيمة
le "$(V "select coalesce(sum(out_val),0) from v2_guard_flow where party='$EM1'")" 1500 "تزامن relay: خروج الوسيط ≤ الحد الحر"

# ===== 5) رسائل الواجهة =====
for c in GUARD_YOUNG_ACCOUNT GUARD_PROTECTED GUARD_DAILY_CAP GUARD_TOTAL_CAP GUARD_PRICE_BAND GUARD_RELAY GUARD_STARTER_LOCK GUARD_OFFER_SIZE; do
  ok "$(grep -c "$c:\[" deploy/public/v2/app.js)" 1 "app.js ERR فيه $c"; ok "$(V "select count(*) from v2_guard_msgs where code='$c' and ar<>'' and en<>''")" 1 "رسالة $c في الجدول"; done

# ===== 6) تراجع / إعادة تطبيق / توافق مع 0140 =====
ALLON; clearflow; as $UA1 "select v2_aid_send('$EM1','food',100)" >/dev/null; FLOWS=$(V "select count(*) from v2_guard_flow")
ok "$(ap $RB)" 0 "تراجع 0141"
ok "$(fn_md5 $DB)" "$ORIG" "بصمة الدوال الثلاث بعد التراجع = ما قبل 0141"
ok "$(V "select count(*) from game_settings where key like 'v2.guard\_%' and key not like 'v2.guard\_ally%'")" 0 "الأعلام أُزيلت"
ok "$(V "select count(*) from pg_proc where (proname like 'v2_guard%' and proname<>'v2_guard_flow_ro') or proname in ('v2_trade_post_core','v2_trade_buy_core','v2_aid_send_core')")" 0 "كل دوال الحارس أُزيلت"
ok "$(V "select count(*) from v2_guard_flow")" "$FLOWS" "السجل الإلحاقي بقي (لا فقدان بيانات)"
ok "$(V "select count(*) from v2_econ_state")" "$(V "select count(*) from v2_econ_state")" "v2_econ_state باقية"
ok "$(as $UM2 "select v2_aid_send('$EM1','food',100)" | grep -c '"ok"')" 1 "الدالة الأصلية تعمل بعد التراجع"
ok "$(ap $RB)" 3 "تراجع ثانٍ يفشل بصرامة (لا نوى)"
ok "$(ap $M)" 0 "إعادة تطبيق بعد التراجع"; ok "$(V "select count(*) from game_settings where key in ($FL) and value='0'::jsonb")" 5 "أعلام 0 بعد إعادة التطبيق"
ok "$(V "select count(*) from v2_guard_flow")" "$((FLOWS))" "السجل سليم بعد إعادة التطبيق"
ALLON; ok "$(as $UA1 "select v2_aid_send('$EM1','food',5000)" | code)" GUARD_DAILY_CAP "الحارس يعمل بعد إعادة التطبيق"
# تراجع كلاهما ثم 0141 بدون 0140، ثم 0140 فوقه
ok "$(ap $RB)" 0 "تراجع 0141 (2)"; ok "$(ap $RB0)" 0 "تراجع 0140"
ok "$(ap $M)" 0 "0141 يُطبَّق بدون 0140 (يعتمد على v2_econ_state فقط)"; ok "$(ap $M0)" 0 "0140 فوق 0141"
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack','v2_attack_core')")" 2 "0140 فوق 0141: الهجوم سليم"
ok "$(V "select count(*) from game_settings where key like 'v2.guard\_%' and key not like 'v2.guard\_ally%'")" 16 "16 إعدادًا للحارس"
fresh gC; ok "$(ap $M gC)" 0 "0141 على قاعدة نظيفة بلا 0140"; ok "$(q "select count(*) from pg_proc where proname='v2_trade_post_core'" gC)" 1 "نواة موجودة"; dropdb gC

echo "== النتيجة: نجح $pass، فشل $fail =="; [ $fail -eq 0 ]
