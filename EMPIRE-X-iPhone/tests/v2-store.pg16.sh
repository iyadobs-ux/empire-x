#!/usr/bin/env bash
# 0132 المتجر التجريبي + سقف التسريع 180 د/يوم على الخادم — PG16 محلي فقط (Sandbox)
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2st}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
read UA EA < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid limit 1")
read UB EB < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid offset 1 limit 1")
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
buy(){ # user product -> paid?
  local r id rc; r=$(as $1 "select v2_purchase_start('$2','$(K)')"); id=$(echo "$r" | grep -o '"id": [0-9]*' | grep -o '[0-9]*'); rc=$(echo "$r" | grep -o '"receipt": "[a-f0-9]*"' | grep -o '[a-f0-9]\{32\}')
  [ -z "$id" ] && { echo "$r" | grep -o '[A-Z]*_[A-Z_]*' | head -1; return; }
  as $1 "select v2_purchase_confirm($id,'$rc')" | grep -o 'ok' | head -1; }
# ===== سقف التسريع =====
ok "$(V "select value from game_settings where key='v2.speedup_daily_max_min'")" 180 "السقف 180 دقيقة"
V "update empire_resources set amount=100000 where empire_id='$EA' and res_code='speedup_min'; delete from build_queue where empire_id='$EA'; delete from audit_log where action='v2.speedup'" >/dev/null
Q=$(psql -X -qtA -d $DB -c "delete from build_queue where empire_id='$EA'; insert into build_queue(empire_id,building_code,from_level,to_level,started_at,ends_at,state) values('$EA','farm',1,2,now(),now()+interval '30 hours','active') returning id" 2>&1 | grep -E '^[0-9a-f-]{36}$' | head -1)
ok "$(as $UA "select v2_speedup('$Q',100,'$(K)')" | grep -c '"ok": true')" 1 "تسريع 100 د مقبول"
ok "$(as $UA "select v2_speedup('$Q',100,'$(K)')" | grep -o SPEEDUP_DAILY_LIMIT)" SPEEDUP_DAILY_LIMIT "تسريع إضافي يتجاوز 180 مرفوض"
ok "$(as $UA "select v2_speedup('$Q',80,'$(K)')" | grep -c '"ok": true')" 1 "حتى 180 بالضبط مقبول"
ok "$(as $UA "select v2_speedup('$Q',1,'$(K)')" | grep -o SPEEDUP_DAILY_LIMIT)" SPEEDUP_DAILY_LIMIT "الدقيقة 181 مرفوضة"
# شراء حزم كثيرة لا يتجاوز السقف
for i in 1 2 3 4; do buy $UA speed_s >/dev/null; done
V "update empire_resources set amount=100000 where empire_id='$EA' and res_code='speedup_min'" >/dev/null
ok "$(as $UA "select v2_speedup('$Q',60,'$(K)')" | grep -o SPEEDUP_DAILY_LIMIT)" SPEEDUP_DAILY_LIMIT "حزم متعددة لا تتجاوز السقف"
ok "$(as $UA "select v2_gems_speedup(1)" | grep -c '"ok": true')" 1 "تحويل جواهر إلى رصيد ممكن"
ok "$(as $UA "select v2_speedup('$Q',60,'$(K)')" | grep -o SPEEDUP_DAILY_LIMIT)" SPEEDUP_DAILY_LIMIT "الجواهر لا تتجاوز السقف أيضًا"
# تزامن: 10 طلبات متوازية بمفاتيح مختلفة من حساب جديد التسريع
V "delete from audit_log where action='v2.speedup'" >/dev/null
for i in $(seq 10); do as $UA "select v2_speedup('$Q',60,'$(K)')" >/dev/null & done; wait
ok "$(V "select coalesce(sum((detail->>'minutes')::numeric),0)<=180 from audit_log where action='v2.speedup'")" t "تزامن 10 طلبات: المجموع ≤ 180"
# إعادة الطلب بنفس المفتاح لا تخصم مرتين
V "delete from audit_log where action='v2.speedup'" >/dev/null; k=$(K); b0=$(V "select amount from empire_resources where empire_id='$EA' and res_code='speedup_min'")
as $UA "select v2_speedup('$Q',30,'$k')" >/dev/null; as $UA "select v2_speedup('$Q',30,'$k')" >/dev/null
ok "$(V "select $b0-amount from empire_resources where empire_id='$EA' and res_code='speedup_min'")" 30 "idempotency التسريع"
# ===== المتجر =====
ok "$(V "select count(*) from v2_shop_defs where code in ('advisor_30','skin_gold','season_pass_1','offer_season_1')")" 4 "منتجات جديدة"
ok "$(V "select price_sar from v2_shop_defs where code='advisor_30'")" 14.99 "المستشار 14.99 ريال (تجريبي غير نهائي)"
ok "$(as $UA "select v2_advisor_report()" | grep -o ADVISOR_REQUIRED)" ADVISOR_REQUIRED "تقرير المستشار يتطلب اشتراكًا"
ok "$(buy $UA advisor_30)" ok "شراء المستشار (Sandbox)"
ok "$(as $UA "select (v2_advisor_report())->>'ok'")" true "تقرير المستشار يعمل"
ok "$(V "select ends_at > now()+interval '29 days' from v2_subs where empire_id='$EA' and kind='advisor'")" t "انتهاء الاشتراك +30 يوم"
V "update v2_purchases set created_at=now()-interval '2 days'" >/dev/null; buy $UA advisor_30 >/dev/null; ok "$(V "select ends_at < now()+interval '61 days' and ends_at > now()+interval '59 days' from v2_subs where empire_id='$EA' and kind='advisor'")" t "التجديد يمدّد ولا يكرر الصف"
ok "$(V "select count(*) from v2_subs where empire_id='$EA' and kind='advisor'")" 1 "صف اشتراك واحد"
V "update v2_subs set ends_at=now()-interval '1 minute' where empire_id='$EA' and kind='advisor'" >/dev/null
ok "$(as $UA "select v2_advisor_report()" | grep -o ADVISOR_REQUIRED)" ADVISOR_REQUIRED "بعد الانتهاء يُقفل"
ok "$(as $UB "select v2_advisor_report()" | grep -o ADVISOR_REQUIRED)" ADVISOR_REQUIRED "حساب آخر لا يستفيد من اشتراك غيره"
# مظهر وتذكرة: مرة واحدة فقط
ok "$(buy $UA skin_gold)" ok "شراء مظهر"
ok "$(buy $UA skin_gold)" ALREADY_OWNED "لا شراء مكرر للمظهر"
ok "$(buy $UA season_pass_1)" ok "تذكرة الموسم"
ok "$(buy $UA season_pass_1)" ALREADY_OWNED "لا تذكرة مكررة"
ok "$(V "select count(*) from v2_entitlements where empire_id='$EA'")" 2 "استحقاقان"
# عرض موسمي: ضمن النافذة وخارجها
ok "$(buy $UA offer_season_1)" ok "عرض موسمي ضمن النافذة"
V "update v2_shop_defs set avail_to=now()-interval '1 hour' where code='offer_season_1'" >/dev/null
ok "$(buy $UA offer_season_1)" OFFER_EXPIRED "عرض منتهٍ مرفوض"
ok "$(as $UA "select v2_shop_list()" | grep -c offer_season_1)" 0 "العرض المنتهي يختفي من القائمة"
# لا تسليم مزدوج: تأكيد الإيصال مرتين
r=$(as $UB "select v2_purchase_start('gems_s','$(K)')"); id=$(echo "$r"|grep -o '"id": [0-9]*'|grep -o '[0-9]*'); rc=$(echo "$r"|grep -o '[a-f0-9]\{32\}'); g0=$(V "select amount from empire_resources where empire_id='$EB' and res_code='gems'")
as $UB "select v2_purchase_confirm($id,'$rc')" >/dev/null; as $UB "select v2_purchase_confirm($id,'$rc')" >/dev/null
ok "$(V "select amount-$g0 from empire_resources where empire_id='$EB' and res_code='gems'")" 100 "تأكيد مكرر لا يضاعف الجواهر"
for i in $(seq 8); do as $UB "select v2_purchase_confirm($id,'$rc')" >/dev/null & done; wait
ok "$(V "select amount-$g0 from empire_resources where empire_id='$EB' and res_code='gems'")" 100 "تأكيد متزامن لا يضاعف"
# إيصال خاطئ، شراء حساب آخر
ok "$(as $UA "select v2_purchase_confirm($id,'$rc')" | grep -o PURCHASE_NOT_FOUND)" PURCHASE_NOT_FOUND "لا تأكيد بإيصال حساب آخر"
# استرجاع المشتريات
ok "$(as $UA "select (v2_purchase_restore())->>'ok'")" true "restore يعمل"
ok "$(as $UA "select jsonb_array_length((v2_purchase_restore())->'entitlements')")" 2 "restore يعيد الاستحقاقات"
# سقف الإنفاق اليومي
V "update v2_purchases set status='paid' where user_id='$UB'; delete from v2_purchases where user_id='$UB' and false" >/dev/null
V "insert into v2_purchases(empire_id,user_id,product,amount_sar,receipt,idem,status) values('$EB','$UB','gems_l',190,'x','capidem1','paid')" >/dev/null
ok "$(as $UB "select v2_purchase_start('gems_l','$(K)')" | grep -o SPEND_CAP)" SPEND_CAP "سقف الإنفاق اليومي"
ok "$(as $UB "select v2_purchase_start('gems_s','x')" | grep -o IDEM_REQUIRED)" IDEM_REQUIRED "المفتاح مطلوب"
ok "$(V "select (v2_num('v2.real_payments',0))")" 0 "لا دفع حقيقي"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
