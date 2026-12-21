#!/usr/bin/env bash
# 0145: «المتبقي اليوم» في v2_shop_list = نفس شروط v2_purchase_start (paid+pending، نفس الحساب والمنتج والنافذة 24س).
# محلي فقط (PG16، قاعدة معزولة باسم فريد). مع 0140–0142 ثم 0145 ثم تراجع وإعادة تطبيق. مبالغ فعلية غير صفرية.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2lt_$$
trap 'dropdb --if-exists $DB 2>/dev/null' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/014{0,1,2}_*.sql; do ap $f >/dev/null; done
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 6")
UA=${B[0]% *}; EA=${B[0]#* }; UB=${B[1]% *}; EB=${B[1]#* }; UC=${B[2]% *}; EC=${B[2]#* }; UD=${B[3]% *}; ED=${B[3]#* }
V "update game_settings set value='1' where key='v2.sandbox_payments'; update game_settings set value='0' where key='v2.real_payments'" >/dev/null
left(){ as $1 "select (select (p->>'left_today') from jsonb_array_elements((v2_shop_list())->'products') p where p->>'code'='$2')"; }
st(){ as $1 "select v2_purchase_start('$2','$(K)')" | grep -o 'DAILY_LIMIT\|SPEND_CAP\|"status": "[a-z]*"' | head -1; }
ins(){ V "insert into v2_purchases(empire_id,user_id,product,amount_sar,receipt,idem,status,created_at) select '$1','$2','$3',19.99,'r','i'||g||'$RANDOM$RANDOM','$4',now()-interval '$5' from generate_series(1,$6) g" >/dev/null; }
# 0) خط الأساس: بلا 0145 العرض يخالف البدء (الخلل المثبت)
ok "$(left $UA gems_m)" 5 "أساس: 5 متبقية"
ins $EA $UA gems_m pending '1 minute' 5
ok "$(st $UA gems_m)" DAILY_LIMIT "قبل 0145: البدء يرفض بسبب pending"
ok "$(left $UA gems_m)" 5 "قبل 0145: العرض يخطئ (يعرض 5)"
ok "$(ap supabase/migrations/0145_v2_shop_left_today_DRAFT.sql)" 0 "تطبيق 0145"
# 1) pending يُحسب
ok "$(left $UA gems_m)" 0 "pending يُحسب في العرض"
ok "$(st $UA gems_m)" DAILY_LIMIT "pending يرفض البدء"
# 2) ملغاة/فاشلة/مستردة لا تُحسب
V "update v2_purchases set status='failed' where empire_id='$EA' and product='gems_m'" >/dev/null
ok "$(left $UA gems_m)" 5 "failed لا تُحسب"
V "update v2_purchases set status='refunded' where empire_id='$EA' and product='gems_m'" >/dev/null
ok "$(left $UA gems_m)" 5 "refunded لا تُحسب"
ok "$(st $UA gems_m)" '"status": "pending"' "البدء مسموح بعد الإلغاء"
# 3) paid + pending مختلطة
V "delete from v2_purchases where empire_id='$EA' and product='gems_m'" >/dev/null
ins $EA $UA gems_m paid '2 hours' 2; ins $EA $UA gems_m pending '3 hours' 3
ok "$(left $UA gems_m)" 0 "2 paid + 3 pending = 0"
ok "$(st $UA gems_m)" DAILY_LIMIT "مختلطة: البدء يرفض"
# 4) منتهية: أقدم من 24 ساعة لا تُحسب، وأقدم من 30 دقيقة (لا تُؤكَّد) لكن ضمن 24س تُحسب كما في البدء
V "delete from v2_purchases where empire_id='$EA' and product='gems_m'" >/dev/null
ins $EA $UA gems_m pending '25 hours' 5
ok "$(left $UA gems_m)" 5 "أقدم من 24س لا تُحسب"
ok "$(st $UA gems_m)" '"status": "pending"' "البدء مسموح بعد 24س"
V "delete from v2_purchases where empire_id='$EA' and product='gems_m'" >/dev/null
ins $EA $UA gems_m pending '2 hours' 4
ok "$(left $UA gems_m)" 1 "pending قديمة ضمن 24س تُحسب (مطابق للبدء)"
ok "$(st $UA gems_m)" '"status": "pending"' "الخامسة مسموحة"
ok "$(left $UA gems_m)" 0 "بعد الخامسة 0"
ok "$(st $UA gems_m)" DAILY_LIMIT "السادسة مرفوضة"
# 5) عزل الحسابات والمنتجات
ok "$(left $UB gems_m)" 5 "حساب آخر غير متأثر"
ok "$(left $UA gems_s)" 5 "منتج آخر غير متأثر"
# 6) تزامن: 8 طلبات بدء متزامنة لمنتج حده 5 = 5 فقط وبعدها العرض 0
for i in 1 2 3 4 5 6 7 8; do as $UC "select v2_purchase_start('gems_m','$(K)')" >/dev/null & done; wait
ok "$(V "select count(*) from v2_purchases where empire_id='$EC' and product='gems_m' and status='pending'")" 5 "تزامن: 5 عمليات فقط"
ok "$(left $UC gems_m)" 0 "تزامن: العرض 0"
# 7) عدادات الإنفاق بمبالغ فعلية غير صفرية: الخادم (v2_purchase_history) مقابل الجدول
V "delete from v2_purchases where empire_id='$ED'" >/dev/null
ins $ED $UD gems_m paid '1 hour' 2; ins $ED $UD gems_m pending '1 hour' 1; ins $ED $UD gems_m failed '1 hour' 4; ins $ED $UD gems_m paid '40 days' 3
ok "$(as $UD "select ((v2_purchase_history())->>'spent_day')::numeric")" 59.97 "spent_day = 3 × 19.99 (paid+pending فقط)"
ok "$(as $UD "select ((v2_purchase_history())->>'spent_month')::numeric")" 59.97 "spent_month يستثني >30 يومًا والفاشلة"
ok "$(V "select sum(amount_sar) from v2_purchases where user_id='$UD' and status in ('paid','pending') and created_at>now()-interval '24 hours'")" 59.97 "مطابقة الجدول"
V "update game_settings set value='70' where key='v2.spend_cap_sar_daily'" >/dev/null
ok "$(as $UD "select (v2_purchase_history())->>'cap_day'")" 70 "سقف الخادم 70 يظهر"
ok "$(st $UD vip_30)" SPEND_CAP "59.97+14.99 > 70 = SPEND_CAP"
V "update game_settings set value='200' where key='v2.spend_cap_sar_daily'" >/dev/null
# 8) تراجع وإعادة تطبيق
ok "$(ap supabase/rollback/rollback_0145.sql)" 0 "تراجع 0145"
ok "$(left $UC gems_m)" 5 "بعد التراجع: يعود سلوك paid فقط"
ok "$(ap supabase/migrations/0145_v2_shop_left_today_DRAFT.sql)" 0 "إعادة تطبيق"
ok "$(left $UC gems_m)" 0 "بعد الإعادة: pending تُحسب"
ok "$(V "select count(*) from information_schema.routine_privileges where routine_name='v2_shop_list' and grantee in ('anon','PUBLIC')")" 0 "لا صلاحية anon/public"
echo "STORE-LEFT-TODAY: pass=$pass fail=$fail"; [ $fail = 0 ]
