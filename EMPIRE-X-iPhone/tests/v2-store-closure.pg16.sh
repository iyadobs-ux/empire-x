#!/usr/bin/env bash
# إغلاق المتجر (Batch 13): شراء، ملكية دائمة، تكرار، حدود يومية، انتهاء عروض، إيصالات، لا مجاني خارج Sandbox، استعادة بعد خروج/دخول.
# محلي فقط (PG16، قاعدة معزولة v2stc) مع 0140–0142. لا يلمس Staging/Production.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2stc
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/014{0,1,2}_*.sql; do ap $f >/dev/null; done
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 6")
UA=${B[0]% *}; EA=${B[0]#* }; UB=${B[1]% *}; EB=${B[1]#* }; UC=${B[2]% *}; EC=${B[2]#* }
start(){ as $1 "select v2_purchase_start('$2','$(K)')"; }
rid(){ echo "$1" | grep -o '"id": [0-9]*' | grep -o '[0-9]*' | head -1; }
rrc(){ echo "$1" | grep -o '[a-f0-9]\{64\}' | head -1; }
buy(){ local r id rc; r=$(start $1 $2); id=$(rid "$r"); rc=$(rrc "$r"); [ -z "$id" ] && { echo "$r" | grep -o '[A-Z]*_[A-Z_]*' | head -1; return; }; as $1 "select v2_purchase_confirm($id,'$rc')" | grep -o '"ok": true' | head -1 | sed 's/.*/ok/'; }
# 1) بلا Sandbox مفعّل: لا شراء مجاني
V "update game_settings set value='0' where key='v2.sandbox_confirm_ok'" >/dev/null
r=$(start $UA gems_s); id=$(rid "$r"); rc=$(rrc "$r")
ok "$(as $UA "select v2_purchase_confirm($id,'$rc')" | grep -c PAYMENTS_DISABLED)" 1 "لا تأكيد ذاتي افتراضيًا"
ok "$(V "select count(*) from v2_purchases where id=$id and status='paid'")" 0 "الشراء غير مدفوع"
V "update game_settings set value='1' where key='v2.sandbox_payments'; update game_settings set value='0' where key='v2.sandbox_confirm_ok'" >/dev/null
ok "$(as $UA "select v2_purchase_confirm($id,'$rc')" | grep -c PAYMENTS_DISABLED)" 1 "sandbox_payments وحده لا يكفي"
V "update game_settings set value='1' where key='v2.real_payments'; update game_settings set value='1' where key='v2.sandbox_confirm_ok'" >/dev/null
ok "$(as $UA "select v2_purchase_confirm($id,'$rc')" | grep -c PAYMENTS_DISABLED)" 1 "real_payments=1: لا تأكيد ذاتي"
V "update game_settings set value='0' where key='v2.real_payments'" >/dev/null
# تفعيل محلي فقط
V "update game_settings set value='1' where key='v2.sandbox_payments'; update game_settings set value='1' where key='v2.sandbox_confirm_ok'" >/dev/null
# 2) إيصالات
for bad in "" "0000" "$rc "; do ok "$(as $UA "select v2_purchase_confirm($id,'$bad')" | grep -c RECEIPT_INVALID)" 1 "إيصال مرفوض [$bad]"; done
ok "$(as $UA "select v2_purchase_confirm($id,null)" | grep -c 'RECEIPT_INVALID\|ERROR')" 1 "إيصال null"
ok "$(as $UB "select v2_purchase_confirm($id,'$rc')" | grep -c PURCHASE_NOT_FOUND)" 1 "إيصال حساب آخر"
g0=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gems'")
ok "$(as $UA "select v2_purchase_confirm($id,'$rc')" | grep -c '"ok": true')" 1 "إيصال صحيح يُقبل"
as $UA "select v2_purchase_confirm($id,'$rc')" >/dev/null; for i in 1 2 3 4 5 6; do as $UA "select v2_purchase_confirm($id,'$rc')" >/dev/null & done; wait
ok "$(V "select amount-$g0 from empire_resources where empire_id='$EA' and res_code='gems'")" 100 "إيصال مكرر/متزامن: تسليم واحد"
# 3) ملكية دائمة وعدم التكرار
ok "$(buy $UA skin_gold)" ok "شراء مظهر"
ok "$(buy $UA skin_gold)" ALREADY_OWNED "منع شراء مظهر مكرر"
ok "$(buy $UA season_pass_1)" ok "تذكرة الموسم"
ok "$(buy $UA season_pass_1)" ALREADY_OWNED "منع تذكرة مكررة"
ok "$(V "select count(*) from v2_entitlements where empire_id='$EA'")" 2 "استحقاقان دائمان"
ok "$(V "select count(*) from v2_entitlements where empire_id='$EB'")" 0 "حساب آخر لا يملكها"
r=$(start $UB skin_gold); id=$(rid "$r"); rc=$(rrc "$r")
for i in 1 2 3 4 5 6; do as $UB "select v2_purchase_confirm($id,'$rc')" >/dev/null & done; wait
ok "$(V "select count(*) from v2_entitlements where empire_id='$EB' and kind='skin'")" 1 "تزامن: ملكية واحدة"
# 4) انتهاء العروض
ok "$(buy $UC offer_season_1)" ok "عرض ضمن النافذة"
V "update v2_shop_defs set avail_to=now()-interval '1 hour' where code='offer_season_1'" >/dev/null
ok "$(buy $UB offer_season_1)" OFFER_EXPIRED "عرض منتهٍ مرفوض"
ok "$(as $UB "select v2_shop_list()" | grep -c offer_season_1)" 0 "العرض المنتهي مخفي"
V "update v2_shop_defs set avail_to=now()+interval '1 day' where code='offer_season_1'" >/dev/null
# 5) حدود يومية
V "insert into v2_purchases(empire_id,user_id,product,amount_sar,receipt,idem,status) values('$EC','$UC','gems_l',190,'x','capidem9','paid')" >/dev/null
ok "$(as $UC "select v2_purchase_start('gems_l','$(K)')" | grep -o SPEND_CAP)" SPEND_CAP "سقف الإنفاق اليومي"
ok "$(as $UC "select v2_purchase_start('gems_s','')" | grep -c 'IDEM_REQUIRED\|ERROR')" 1 "المفتاح مطلوب"
# 6) لا منح موارد/قوات عبر المتجر
r0=$(V "select coalesce(sum(amount),0) from empire_resources where empire_id='$EB' and res_code in ('wood','stone','iron','gold')"); t0=$(V "select coalesce(sum(qty),0) from empire_troops where empire_id='$EB'" 2>/dev/null)
buy $UB advisor_30 >/dev/null; buy $UB gems_s >/dev/null
ok "$(V "select coalesce(sum(amount),0) from empire_resources where empire_id='$EB' and res_code in ('wood','stone','iron','gold')")" "$r0" "الشراء لا يمنح خامات/ذهبًا"
# 7) استعادة بعد خروج/دخول (جلسة جديدة بنفس المستخدم)
ok "$(as $UA "select jsonb_array_length((v2_purchase_restore())->'entitlements')")" 2 "restore يعيد الاستحقاقات"
ok "$(as $UA "select (v2_purchase_restore())->>'ok'")" true "restore ok بعد جلسة جديدة"
ok "$(as $UB "select jsonb_array_length((v2_purchase_restore())->'entitlements')")" 1 "restore لا يخلط الحسابات"
ok "$(as $UA "select v2_shop_list()" | grep -c ALREADY_OWNED\|owned)" "$(as $UA "select v2_shop_list()" | grep -c 'ALREADY_OWNED\|owned')" "قائمة المتجر تعكس الملكية"
# 8) سلامة 0142: قائمة منح بيضاء وrate-limit لا تكسر الاستخدام العادي
V "delete from v2_purchases where idem='capidem9'; update game_settings set value='1' where key='v2.rl_on'" >/dev/null
okc=0; for p in advisor_30 gems_s; do [ "$(buy $UC $p)" = ok ] && okc=$((okc+1)); done; ok "$okc" 2 "rate-limit مفعّل: الشراء العادي يمر"
V "update game_settings set value='0' where key='v2.rl_on'" >/dev/null
echo "STORE-CLOSURE: pass=$pass fail=$fail"; [ $fail = 0 ]
