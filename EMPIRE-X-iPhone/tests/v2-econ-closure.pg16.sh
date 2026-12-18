#!/usr/bin/env bash
# اختبار 0140 (مسودة إغلاق الاقتصاد) على PG16 محلي: نسخة من v2b8 → v2econ. بيانات اصطناعية فقط، بلا أي اتصال خارجي.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-closure.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2econ
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
M=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; RB=supabase/rollback/rollback_0140.sql
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source db $SRC"; exit 1; }
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 12")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
setup(){ V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices; insert into v2_troops(empire_id,code,n) select empire_id,'infantry',300000 from empire_state on conflict (empire_id,code) do update set n=300000; update empire_resources set amount=1000000 where res_code in ('gold','wood','stone','iron','food'); update game_settings set value='0' where key in ('v2.match_min_ratio','v2.attack_cooldown_min','v2.shield_h_per_defeat','v2.loot_min_ratio'); update v2_troops set n=100 where code='infantry' and empire_id in ('$(E 1)','$(E 5)','$(E 9)','$(E 10)','$(E 11)')" >/dev/null; }
T=$(E 1)
# ===== 1) تطبيق =====
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $M >/dev/null 2>&1; ok "$?" 0 "تطبيق 0140"
ok "$(V "select count(*) from game_settings where key like 'v2.econ_%'")" 9 "9 إعدادات"
ok "$(V "select count(*) from game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_iron_on','v2.econ_starter_on') and value='0'::jsonb")" 3 "الأعلام الثلاثة الافتراضية 0"
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack','v2_attack_core','v2_econ_settle','v2_econ_defeats_recent')")" 4 "الدوال موجودة"
ok "$(V "select value from game_settings where key='econ_enforce_shares'")" 0 "econ_enforce_shares لم يُمَسّ"
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $M >/dev/null 2>&1; ok "$?" 0 "إعادة تطبيق مباشرة (idempotent)"
ok "$(V "select count(*) from pg_proc where proname='v2_attack_core'")" 1 "نواة واحدة فقط بعد التطبيق المزدوج"
# ===== 2) الأعلام مغلقة = لا تغيير =====
setup
ok "$(V "select count(*) from v2_econ_state")" 0 "لا حالة قبل أي تسوية"
I0=$(V "select amount from empire_resources where empire_id='$T' and res_code='iron'"); V "select v2_econ_settle('$T')" >/dev/null
ok "$(V "select amount from empire_resources where empire_id='$T' and res_code='iron'")" "$I0" "أعلام مغلقة: الحديد لا يتغير"
ok "$(V "select count(*) from v2_econ_state")" 0 "أعلام مغلقة: لا صفوف حالة"
V "select v2_settle_at('$T', now())" >/dev/null; ok "$(V "select count(*) from v2_econ_state")" 0 "v2_settle_at مع أعلام مغلقة لا ينشئ حالة"
for i in 2 3 4 6; do as $(U $i) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" >/dev/null; done
ok "$(V "select count(*) from v2_battles where defender='$T'")" 4 "سقف مغلق: 4 هجمات تمر كما كانت"
# ===== 3) سقف الهزائم مفعّل =====
V "update game_settings set value='1' where key='v2.econ_defeat_cap_on'; delete from v2_battles" >/dev/null
r1=$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','capk-0000001')"); as $(U 3) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" >/dev/null
ok "$(V "select count(*) from v2_battles where defender='$T' and win and loot<>'{}'")" 2 "هزيمتان مؤثرتان مسجّلتان"
ok "$(as $(U 4) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" | grep -o TARGET_DEFEAT_CAP)" TARGET_DEFEAT_CAP "المهاجم الثالث (تناوب مهاجمين) مرفوض بالسقف"
ok "$(as $(U 5) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" | grep -o TARGET_DEFEAT_CAP)" TARGET_DEFEAT_CAP "الرابع أيضًا"
ok "$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','capk-0000001')")" "$r1" "إعادة نفس المفتاح (idempotent) تعيد الاستجابة الأصلية حتى بعد السقف"
ok "$(V "select count(*) from v2_battles where defender='$T'")" 2 "لا معارك إضافية بعد السقف"
# حلفاء المهاجمين: ثلاثة مهاجمين من تحالف واحد لا يتجاوزون سقف الهدف
V "delete from v2_battles" >/dev/null
for i in 2 3 4 6; do as $(U $i) "select v2_attack('$(E 10)','{\"infantry\":200000}','$(K)')" >/dev/null; done
ok "$(V "select count(*) from v2_battles where defender='$(E 10)'")" 2 "تناوب 4 مهاجمين على هدف: 2 فقط"
# نافذة 72س: معارك أقدم لا تُحتسب
V "update v2_battles set at=now()-interval '73 hours' where defender='$(E 10)'" >/dev/null
ok "$(as $(U 6) "select v2_attack('$(E 10)','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "بعد 73س يُسمح من جديد"
# هزائم المدافع (فوز المدافع) لا تُحتسب: سجل خسارة المهاجم
V "delete from v2_battles; insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 2)','$T',1,1,false,'{}','{}','{}',now() from empires where id='$T'; insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 3)','$T',1,1,false,'{}','{}','{}',now() from empires where id='$T'" >/dev/null
ok "$(V "select v2_econ_defeats_recent('$T')")" 0 "فوز المدافع لا يُحتسب هزيمة"
# حماية: مهاجم محمي لا يهاجم ولا يفقد/يكسب شيئًا؛ هدف محمي مرفوض
V "delete from v2_battles; update empire_state set protection_state='active' where empire_id='$(E 4)'" >/dev/null
ok "$(as $(U 4) "select v2_attack('$T','{\"infantry\":10}','$(K)')" | grep -o ATTACKER_PROTECTED)" ATTACKER_PROTECTED "مهاجم تحت الحماية يُرفض"
ok "$(V "select protection_state from empire_state where empire_id='$(E 4)'")" active "الحماية لم تُلغَ ولا معركة"
ok "$(as $(U 5) "select v2_attack('$(E 4)','{\"infantry\":10}','$(K)')" | grep -o TARGET_PROTECTED)" TARGET_PROTECTED "هدف محمي مرفوض"
ok "$(V "select count(*) from v2_battles")" 0 "لا معارك من محمٍ/على محمي"
V "update empire_state set protection_state='ended' where empire_id='$(E 4)'" >/dev/null
# تزامن: 8 مهاجمين متوازين على هدف واحد = لا أكثر من N
V "delete from v2_battles" >/dev/null; T2=$(E 11)
for i in 2 3 4 5 6 7 8 9; do (as $(U $i) "select v2_attack('$T2','{\"infantry\":200000}','$(K)')" >/dev/null) & done; wait
ok "$(V "select count(*) from v2_battles where defender='$T2' and win and loot<>'{}'")" 2 "تزامن: لا يتجاوز السقف (N=2)"
V "update game_settings set value='3' where key='v2.econ_defeat_cap_n'; delete from v2_battles" >/dev/null; T3=$(E 5)
for i in 2 3 4 6 7 8; do (as $(U $i) "select v2_attack('$T3','{\"infantry\":200000}','$(K)')" >/dev/null) & done; wait
ok "$(V "select count(*) from v2_battles where defender='$T3' and win and loot<>'{}'")" 3 "تزامن: N=3"
V "update game_settings set value='2' where key='v2.econ_defeat_cap_n'; update game_settings set value='0' where key='v2.econ_defeat_cap_on'; delete from v2_battles" >/dev/null
# ===== 4) حديد الصيانة المتدرج =====
X=$(E 6); V "update game_settings set value='1' where key='v2.econ_iron_on'; delete from v2_econ_state; update buildings set level=0 where empire_id='$X'; update buildings set level=20 where empire_id='$X' and ctid in (select ctid from buildings where empire_id='$X' limit 5); update empires set created_at=now()-interval '30 days' where id='$X'; update empire_resources set amount=100000 where empire_id='$X' and res_code='iron'" >/dev/null
TOT=$(V "select sum(level) from buildings where empire_id='$X'")
V "insert into v2_econ_state(empire_id,iron_settled_at) values ('$X', now()-interval '5 hours')" >/dev/null; V "select v2_econ_settle('$X')" >/dev/null
EXP=$(V "select round(100.0*$TOT/24*5)")   # مجموع 100 => شريحة ≤120 => 100
ok "$TOT" 100 "مجموع المستويات الاصطناعي"
ok "$(V "select round(100000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$EXP" "الشريحة (≤120 مستوى → 100/مستوى/يوم) لـ5 ساعات"
V "update buildings set level=60 where empire_id='$X' and ctid in (select ctid from buildings where empire_id='$X' limit 5); update empire_resources set amount=100000 where empire_id='$X' and res_code='iron'; update v2_econ_state set iron_settled_at=now()-interval '2 hours' where empire_id='$X'" >/dev/null
TOT=$(V "select sum(level) from buildings where empire_id='$X'"); V "select v2_econ_settle('$X')" >/dev/null   # 300 => شريحة أخيرة 300
ok "$(V "select round(100000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$(V "select round(280.0*$TOT/24*2)")" "الشريحة العليا (280) لساعتين"
# عدم الذهاب تحت الصفر
V "update empire_resources set amount=50 where empire_id='$X' and res_code='iron'; update v2_econ_state set iron_settled_at=now()-interval '10 hours' where empire_id='$X'" >/dev/null; V "select v2_econ_settle('$X')" >/dev/null
ok "$(V "select amount from empire_resources where empire_id='$X' and res_code='iron'")" 0 "الحديد لا يصبح سالبًا"
# سقف 12 ساعة لكل تسوية
V "update v2_econ_state set iron_settled_at=now()-interval '30 hours' where empire_id='$X'" >/dev/null; V "select v2_econ_settle('$X')" >/dev/null
ok "$(V "select (iron_settled_at > now()-interval '19 hours' and iron_settled_at < now()-interval '17 hours')::int from v2_econ_state where empire_id='$X'")" 1 "تسوية 12 ساعة كحد أقصى"
# إعفاء 14 يومًا
V "update empires set created_at=now()-interval '5 days' where id='$X'; update empire_resources set amount=100000 where empire_id='$X' and res_code='iron'; update v2_econ_state set iron_settled_at=now()-interval '5 hours' where empire_id='$X'" >/dev/null; V "select v2_econ_settle('$X')" >/dev/null
ok "$(V "select amount from empire_resources where empire_id='$X' and res_code='iron'")" 100000 "ضمن 14 يومًا: لا صيانة"
ok "$(V "select (iron_settled_at > now()-interval '1 minute')::int from v2_econ_state where empire_id='$X'")" 1 "حدّ الإعفاء: المؤشر تقدّم 5 ساعات"
V "update empires set created_at=now()-interval '14 days 150 minutes' where id='$X'; update v2_econ_state set iron_settled_at=now()-interval '5 hours' where empire_id='$X'" >/dev/null; V "select v2_econ_settle('$X')" >/dev/null
ok "$(V "select round(100000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$(V "select round(280.0*$TOT/24*2)")" "انتهاء الإعفاء وسط الفترة: ساعتان فقط تُحتسبان"
# ===== 5) حزمة البداية =====
V "update game_settings set value='0' where key='v2.econ_iron_on'; update game_settings set value='1' where key='v2.econ_starter_on'; delete from v2_econ_state" >/dev/null
Y=$(E 7); V "update empires set created_at=now()-interval '3 days' where id='$Y'; update empire_resources set amount=1000 where empire_id='$Y' and res_code='iron'" >/dev/null
V "select v2_econ_settle('$Y')" >/dev/null; ok "$(V "select amount from empire_resources where empire_id='$Y' and res_code='iron'")" 11000 "حزمة البداية +10000 حديد"
V "select v2_econ_settle('$Y')" >/dev/null; ok "$(V "select amount from empire_resources where empire_id='$Y' and res_code='iron'")" 11000 "مرة واحدة فقط"
ok "$(V "select iron_paid from v2_econ_state where empire_id='$Y'")" 0 "العلم الحديدي مغلق: لا صيانة مع الحزمة وحدها"
Z=$(E 8); V "update empires set created_at=now()-interval '20 days' where id='$Z'; update empire_resources set amount=1000 where empire_id='$Z' and res_code='iron'" >/dev/null
V "select v2_econ_settle('$Z')" >/dev/null; ok "$(V "select amount from empire_resources where empire_id='$Z' and res_code='iron'")" 1000 "لاعب قديم: لا حزمة متأخرة"
ok "$(V "select (starter_granted_at is not null)::int from v2_econ_state where empire_id='$Z'")" 1 "يُسجَّل عدم الأهلية"
V "update game_settings set value='0' where key='v2.econ_starter_on'" >/dev/null
# ===== 6) الأمان =====
ok "$(as $(U 2) "select v2_econ_settle('$T')" | grep -c 'permission denied')" 1 "العميل لا ينفّذ v2_econ_settle"
ok "$(as $(U 2) "select v2_attack_core('$T','{\"infantry\":1}','abcdefgh12')" | grep -c 'permission denied')" 1 "العميل لا ينفّذ النواة مباشرة"
ok "$(as $(U 2) "select * from v2_econ_state" | grep -c 'permission denied')" 1 "العميل لا يقرأ v2_econ_state"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_attack('$T','{}','abcdefgh12')" 2>&1 | grep -c 'permission denied')" 1 "anon لا ينفّذ v2_attack"
# ===== 7) تراجع =====
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $RB >/dev/null 2>&1; ok "$?" 0 "تنفيذ التراجع"
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack_core','v2_econ_settle','v2_econ_defeats_recent')")" 0 "التراجع يزيل الدوال المضافة"
ok "$(V "select count(*) from pg_proc where proname='v2_attack'")" 1 "v2_attack الأصلية عادت"
ok "$(V "select (pg_get_functiondef('v2_attack'::regproc) like '%v2_attack_core%')::int")" 0 "v2_attack ليست الغلاف"
ok "$(V "select (pg_get_functiondef('v2_settle_at'::regproc) like '%v2_econ_settle%')::int")" 0 "v2_settle_at بلا استدعاء الاقتصاد"
ok "$(V "select count(*) from game_settings where key like 'v2.econ_%'")" 0 "الإعدادات أُزيلت"
ok "$(V "select to_regclass('public.v2_econ_state') is null")" t "جدول الحالة أُزيل"
setup; ok "$(as $(U 2) "select v2_attack('$(E 9)','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "الهجوم الأصلي يعمل بعد التراجع"
ok "$(as $(U 2) "select has_function_privilege('anon','v2_attack(uuid,jsonb,text)','execute')" )" f "anon بلا صلاحية بعد التراجع"
# ===== 8) إعادة التطبيق =====
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $M >/dev/null 2>&1; ok "$?" 0 "إعادة التطبيق بعد التراجع"
ok "$(V "select count(*) from game_settings where key in ('v2.econ_defeat_cap_on','v2.econ_iron_on','v2.econ_starter_on') and value='0'::jsonb")" 3 "الأعلام 0 بعد إعادة التطبيق"
V "delete from v2_battles" >/dev/null; ok "$(as $(U 3) "select v2_attack('$(E 9)','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "الهجوم يعمل (أعلام مغلقة)"
echo "v2-econ-closure: pass=$pass fail=$fail"
