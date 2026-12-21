#!/usr/bin/env bash
# تدقيق الدفعة 13: هل تستغل الحسابات المتعددة حزمة الحديد (0140) لنقل القيمة من حساب فرعي (alt) إلى رئيسي (main)؟
# محلي فقط على PG16 (نسخة من v2b8 → v2mal)، بيانات اصطناعية. لا نظام مضاد جديد؛ قياس فقط.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-multiacct-audit.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2mal_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
ge(){ if [ "${1%.*}" -ge "$2" ] 2>/dev/null; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want >= $2)"; fi; }
m(){ echo "MEASURE $*"; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
M=supabase/migrations/0140_v2_econ_closure_DRAFT.sql
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source db $SRC"; exit 1; }
psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $M >/dev/null 2>&1; ok "$?" 0 "تطبيق 0140"
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 4")
UA=${B[0]% *}; EA=${B[0]#* }; UM=${B[1]% *}; EM=${B[1]#* }   # A=alt  M=main
FLAGS(){ V "update game_settings set value='$1' where key in ('v2.econ_starter_on','v2.econ_iron_on','v2.econ_defeat_cap_on')" >/dev/null; }
# إعادة ضبط الزوج كأنهما جديدان: موارد البداية، لا حالة اقتصاد، بلا معارك/تجارة/مساعدات/تحالفات
R(){ V "delete from v2_battles; delete from v2_aid_log; delete from v2_trade_offers; delete from v2_alliance_members; delete from v2_alliances; delete from v2_treaties; delete from v2_econ_state; delete from v2_devices;
 update empires set created_at=now() where id in ('$EA','$EM');
 update empire_resources r set amount=d.start_amount from resource_defs d where d.code=r.res_code and r.empire_id in ('$EA','$EM');
 update empire_state set protection_state='$1' where empire_id in ('$EA','$EM');
 update v2_troops set n=100 where empire_id='$EA'; insert into v2_troops(empire_id,code,n) values ('$EM','infantry',300000) on conflict (empire_id,code) do update set n=300000;
 update game_settings set value='0' where key in ('v2.match_min_ratio','v2.attack_cooldown_min','v2.loot_min_ratio')" >/dev/null; }
IR(){ V "select floor(amount) from empire_resources where empire_id='$1' and res_code='$2'"; }
ALLY(){ as $UA "select v2_ally_create('AUD$RANDOM','A$((RANDOM%90+10))')" >/dev/null; AL=$(V "select alliance_id from v2_alliance_members where empire_id='$EA'"); as $UM "select v2_ally_join('$AL')" >/dev/null; }

for MODE in OFF ON; do
 FLAGS $([ $MODE = ON ] && echo 1 || echo 0)
 echo "===== أعلام 0140: $MODE ====="
 # ---- 1) حزمة البداية ----
 R active; i0=$(IR $EA iron); V "select v2_settle_at('$EA', now())" >/dev/null; i1=$(IR $EA iron); d=$((i1-i0)); m "mode=$MODE starter_delta_iron=$d"
 if [ $MODE = ON ]; then ge "$d" 9900 "ON: الحزمة 10000"; V "select v2_settle_at('$EA', now())" >/dev/null; i2=$(IR $EA iron); ok "$((i2-i1<500?1:0))" 1 "لا تكرار للحزمة"; else ok "$((d<500?1:0))" 1 "OFF: لا حزمة"; fi
 # ---- 2) مساعدة التحالف (alt→main) ----
 R active; V "select v2_settle_at('$EA', now())" >/dev/null; ALLY
 s0=$(IR $EA iron); tot=0
 for day in $(seq 1 14); do
   n=$(V "select greatest(0, floor((amount + coalesce((select sum(n) from v2_aid_log where from_empire='$EA' and res='iron' and at>now()-interval '24 hours'),0))*0.2) - coalesce((select sum(n) from v2_aid_log where from_empire='$EA' and res='iron' and at>now()-interval '24 hours'),0)) from empire_resources where empire_id='$EA' and res_code='iron'")
   if [ "$n" -ge 1 ]; then r=$(as $UA "select v2_aid_send('$EM','iron',$n)"); echo "$r" | grep -q ok && tot=$((tot+n)); fi
   [ $day = 1 ] && { d1=$tot; ok "$(as $UA "select v2_aid_send('$EM','iron',1000)" | grep -o AID_LIMIT)" AID_LIMIT "سقف يومي 20%: ثاني دفعة في اليوم مرفوضة"; ok "$(as $UA "select v2_aid_send('$EM','iron',999999999)" | grep -o AID_LIMIT)" AID_LIMIT "مبلغ ضخم مرفوض"; }
   V "update v2_aid_log set at=at-interval '25 hours'" >/dev/null
 done
 m "mode=$MODE aid_iron_day1=$d1 aid_iron_14d=$tot alt_iron_start=$s0 (الحماية active: المساعدة لم تُمنع)"
 ok "$(as $UA "select v2_aid_send('$EM','gold',10)" | grep -o COUNT_INVALID)" COUNT_INVALID "الذهب لا يُرسل بالمساعدة"
 # بلا تحالف: مرفوضة. بمعاهدة NAP فقط: مرفوضة (المعاهدة لا تفتح المساعدة)
 R active; V "select v2_settle_at('$EA', now())" >/dev/null
 ok "$(as $UA "select v2_aid_send('$EM','iron',100)" | grep -o NOT_ALLIES)" NOT_ALLIES "بلا تحالف: مساعدة مرفوضة"
 as $UA "select v2_treaty_propose('$EM')" >/dev/null; tid=$(V "select max(id) from v2_treaties"); as $UM "select v2_treaty_respond($tid,true)" >/dev/null
 ok "$(V "select status from v2_treaties where id=$tid")" active "معاهدة NAP فعّالة"
 ok "$(as $UA "select v2_aid_send('$EM','iron',100)" | grep -o NOT_ALLIES)" NOT_ALLIES "المعاهدة لا تتيح نقل موارد"
 ok "$(as $UA "select v2_aid_send('$EM','iron',100)" | grep -c AID_LIMIT)" 0 "لا تجاوز"
 # ---- 3) التجارة (بورصة اللاعبين) ----
 R active; V "select v2_settle_at('$EA', now()); select v2_settle_at('$EM', now())" >/dev/null
 bal=$(IR $EA iron); mi=$(IR $EM iron); mf=$(IR $EM food); mg=$(IR $EM gold)
 oid=$(as $UA "select (v2_trade_post('iron',$bal,$bal))->>'id'")      # أدنى سعر مسموح 0.5×المرجع(2) = 1 ذهب/حديد
 ok "$(as $UA "select v2_trade_post('iron',1000,999)" | grep -o PRICE_OUT_OF_RANGE)" PRICE_OUT_OF_RANGE "سعر أقل من 50% مرفوض"
 as $UM "select v2_trade_buy($oid)" >/dev/null; mi2=$(IR $EM iron)
 m "mode=$MODE trade_iron_moved_one_offer=$((mi2-mi)) (alt_iron_before=$bal) price_gold=$bal protection=active"
 # إعادة الذهب: الرئيسي يعرض غذاء بسعر 2× ويشتريه الفرعي
 n2=$((bal/2)); o2=$(as $UM "select (v2_trade_post('food',$n2,$bal))->>'id'"); as $UA "select v2_trade_buy($o2)" >/dev/null
 m "mode=$MODE trade_net_main_gold_delta=$(( $(IR $EM gold)-mg )) net_main_food_delta=$(( $(IR $EM food)-mf )) net_main_iron_delta=$((mi2-mi))"
 # ذهب من الفرعي إلى الرئيسي: الرئيسي يعرض 50000 غذاء بـ100000 ذهب
 ag=$(IR $EA gold); mg0=$(IR $EM gold); R active; V "select v2_settle_at('$EA', now()); select v2_settle_at('$EM', now())" >/dev/null; ag=$(IR $EA gold); mg0=$(IR $EM gold)
 o3=$(as $UM "select (v2_trade_post('food',45000,90000))->>'id'"); as $UA "select v2_trade_buy($o3)" >/dev/null
 m "mode=$MODE trade_gold_moved_alt_to_main=$(( $(IR $EM gold)-mg0 )) (alt_gold_before=$ag) cost_main_food=45000"
 # حد 20 عرضًا/يوم
 R active; V "select v2_settle_at('$EA', now())" >/dev/null; c=0; for i in $(seq 1 22); do as $UA "select v2_trade_post('food',10,15)" | grep -q TRADE_LIMIT && c=$((c+1)); done
 ok "$c" 2 "العرض 21 و22 مرفوضان (TRADE_LIMIT)"
 # ---- 4) الغنائم: main يهاجم alt (غير متحالفين، كلاهما بلا حماية) ----
 for DEV in diffdev samedev; do
  R ended; V "select v2_settle_at('$EA', now())" >/dev/null
  [ $DEV = samedev ] && V "insert into v2_devices(user_id,fp_hash) values ('$UA','fpX'),('$UM','fpX')" >/dev/null
  si=$(IR $EA iron); sg=$(IR $EA gold); : > /tmp/mal_atk.sql
  echo "set role authenticated; select set_config('request.jwt.claim.sub','$UM',false);" >> /tmp/mal_atk.sql
  for day in $(seq 1 14); do
    echo "reset role; update v2_troops set n=300000 where empire_id='$EM' and code='infantry'; set role authenticated;" >> /tmp/mal_atk.sql
    for a in $(seq 1 24); do echo "select v2_attack('$EA','{\"infantry\":200000}','$(K)'); reset role; update v2_battles set at=at-interval '61 minutes'; set role authenticated;" >> /tmp/mal_atk.sql; done
  done
  psql -X -q -d $DB -f /tmp/mal_atk.sql >/dev/null 2>&1
  w=$(V "select count(*) from v2_battles where win and loot<>'{}'"); li=$(V "select coalesce(sum((loot->>'iron')::numeric),0) from v2_battles"); lg=$(V "select coalesce(sum((loot->>'gold')::numeric),0) from v2_battles")
  m "mode=$MODE loot_$DEV 14d wins=$w iron=$li gold=$lg alt_iron_start=$si alt_gold_start=$sg (24 محاولة/يوم، كول داون 61د)"
  [ $MODE = ON ] && ge "$((w<=10?1:0))" 1 "ON: ≤10 فوز في 14 يومًا ($DEV) بسقف N=2/72س"
 done
 # مهاجم/هدف محميان لا نهب
 R active; V "select v2_settle_at('$EA', now())" >/dev/null
 ok "$(as $UM "select v2_attack('$EA','{\"infantry\":10}','$(K)')" | grep -o -E 'ATTACKER_PROTECTED|TARGET_PROTECTED' | head -1)" ATTACKER_PROTECTED "محمي لا يهاجم"
 # الحلفاء لا يهاجمون بعضهم (لا نهب ضمن التحالف)
 R ended; ALLY; ok "$(as $UM "select v2_attack('$EA','{\"infantry\":10}','$(K)')" | grep -o ALLIED_TARGET)" ALLIED_TARGET "الحلفاء لا يهاجمون"
done
# ---- 5) مسح ثابت: كل دوال authenticated التي تكتب empire_resources ----
echo "===== مسح الدوال القابلة للاستدعاء التي تمس empire_resources ====="
psql -X -qtA -d $DB -c "select p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'v2\_%' and has_function_privilege('authenticated',p.oid,'execute') and pg_get_functiondef(p.oid) ~* 'update empire_resources' order by 1" | tr '\n' ' '; echo
# الدوال التي تكتب موارد empire آخر (≠ my_empire) بين اللاعبين: aid_send (p_to) وtrade_buy (البائع) وv2_attack (النهب). البقية ذاتية (rsv/swf/exchange/...) أو إدارية (admin_refund).
ok "$(psql -X -qtA -d $DB -c "select count(*) from pg_proc p where p.proname like 'v2\_%' and has_function_privilege('authenticated',p.oid,'execute') and pg_get_functiondef(p.oid) ~* 'update empire_resources[^;]*(p_to|o\.seller|p_target)'")" 3 "aid_send وtrade_buy فقط (v2_exchange: p_to رمز مورد لا طرف آخر؛ attack عبر النواة)"
echo "v2-multiacct-audit: pass=$pass fail=$fail"
