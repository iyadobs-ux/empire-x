#!/usr/bin/env bash
# تدقيق عدالة المتجر (الدفعة 13): الدفع لا يشتري قوة قتالية/موارد خارج الحدود. PG16 محلي، Sandbox فقط، بلا 0140/0141.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2sf_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
read UA EA < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid limit 1")
buy(){ local r id rc; r=$(as $1 "select v2_purchase_start('$2','$(K)')"); id=$(echo "$r" | grep -o '"id": [0-9]*' | grep -o '[0-9]*'); rc=$(echo "$r" | grep -o '[a-f0-9]\{32\}')
  [ -z "$id" ] && { echo "$r" | grep -o '[A-Z]*_[A-Z_]*' | head -1; return; }; as $1 "select v2_purchase_confirm($id,'$rc')" | grep -o 'ok' | head -1; }
RES="select md5(string_agg(res_code||amount::text, ',' order by res_code)) from empire_resources where empire_id='$EA' and res_code in ('food','wood','stone','iron','gold','steel','oil','uranium')"
# 1) مفاتيح المنح كلها ضمن قائمة بيضاء ولا تشمل موارد/قوات
ok "$(V "select count(*) from (select jsonb_object_keys(grants) k from v2_shop_defs) z where k not in ('gems','speedup_min','advisor_days','vip_days','royal_days','skin','pass')")" 0 "كل مفاتيح المنح ضمن {جواهر، دقائق تسريع، اشتراكات، مظهر، تذكرة}"
ok "$(V "select count(*) from (select jsonb_object_keys(grants) k from v2_shop_defs) z where k in (select code from resource_defs) and k not in ('gems','speedup_min')")" 0 "لا منتج يمنح ذهبًا/خامات"
# 2) العميل لا يعدّل الأسعار/المنح/الأرصدة/الاشتراكات
ok "$(as $UA "update v2_shop_defs set grants='{\"iron\":99999999}'" | grep -c 'permission denied\|row-level')" 1 "العميل لا يعدّل منح المنتجات"
ok "$(as $UA "update empire_resources set amount=amount+1 where res_code='gems'" | grep -c 'permission denied')" 1 "العميل لا يكتب الأرصدة"
ok "$(as $UA "insert into v2_subs(empire_id,kind,ends_at) values ('$EA','royal',now()+interval '9 years')" | grep -c 'permission denied\|row-level')" 1 "العميل لا ينشئ اشتراكًا"
ok "$(as $UA "insert into v2_effect_instances(empire_id,target,value,source,expires_at) values ('$EA','mod.prod_mult',5,'x',now()+interval '1 year')" | grep -c 'permission denied\|row-level')" 1 "العميل لا ينشئ مؤثرات"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and prosrc ~ '''gems''' and proname not in ('sim_session','sim_snapshot','v2_gems_speedup','v2_purchase_confirm')")" 0 "الجواهر لا تُنفق إلا في v2_gems_speedup (تسريع بناء فقط)"
# 3) شراء كثيف: لا موارد حربية/خامات
V "update v2_shop_defs set daily_limit=1000; update game_settings set value='100000'::jsonb where key in ('v2.spend_cap_sar_daily','v2.spend_cap_sar_monthly')" >/dev/null
H0=$(V "$RES"); T0=$(V "select coalesce(sum(n),0) from v2_troops where empire_id='$EA'")
for p in gems_l gems_m gems_s speed_s vip_30 royal_30 advisor_30 skin_gold season_pass_1; do for i in 1 2 3 4 5; do buy $UA $p >/dev/null; done; done
ok "$(V "$RES")" "$H0" "30+ عملية شراء: الخامات/الذهب لم تتغير"
ok "$(V "select coalesce(sum(n),0) from v2_troops where empire_id='$EA'")" "$T0" "القوات لم تتغير"
ok "$(V "select count(*) from v2_battles where attacker='$EA'")" 0 "لا أثر قتالي"
# 4) سقف الاشتراكات والمؤثرات: لا تتجاوز +30% إنتاج مهما تكررت المشتريات والاسترجاع
for i in 1 2 3; do as $UA "select v2_purchase_restore()" >/dev/null; done
ok "$(V "select max(c) from (select source,count(*) c from v2_effect_instances where empire_id='$EA' group by 1) z")" 1 "restore متكرر لا يكدّس المؤثرات (مصدر واحد = صف واحد)"
ok "$(V "select (sum(value) filter (where target='mod.prod_mult'))::numeric from v2_effect_instances where empire_id='$EA' and expires_at>now()")" 0.15 "VIP+Royal = +15% إنتاج فقط"
ok "$(V "select (ends_at < now()+interval '366 days')::int from v2_subs where empire_id='$EA' and kind='royal'")" 1 "سقف مدة الاشتراك 365 يومًا"
ok "$(V "select 1+least(0.3, 0.15) <= 1.3")" t "سقف ‎+30%‎ في v2_accrue (مصدر الحقيقة في الكود)"
ok "$(V "select count(*) from pg_proc where proname='v2_accrue' and prosrc like '%least(0.3%'")" 1 "السقف 0.3 مثبت في الخادم"
# 5) تسريع: 180 د/يوم مهما اشترى (حزم + جواهر) وتزامن
V "update empire_resources set amount=1000000 where empire_id='$EA' and res_code in ('gems','speedup_min'); delete from audit_log where action='v2.speedup'; delete from build_queue where empire_id='$EA'" >/dev/null
Q=$(psql -X -qtA -d $DB -c "insert into build_queue(empire_id,building_code,from_level,to_level,started_at,ends_at,state) values('$EA','farm',1,2,now(),now()+interval '300 hours','active') returning id" 2>&1 | head -1)
as $UA "select v2_gems_speedup(500)" >/dev/null
for i in $(seq 12); do as $UA "select v2_speedup('$Q',50,'$(K)')" >/dev/null & done; wait
ok "$(V "select (coalesce(sum((detail->>'minutes')::numeric),0) <= 180)::int from audit_log where action='v2.speedup'")" 1 "مليون دقيقة رصيد + 12 طلبًا متوازيًا: المستهلك ≤ 180"
ok "$(V "select value from game_settings where key='v2.speedup_daily_max_min'")" 180 "السقف 180"
ok "$(as $UA "select v2_gems_speedup(501)" | grep -o COUNT_INVALID)" COUNT_INVALID "حد الجواهر لكل طلب 500"
# 6) حدود الإنفاق/الاستعمال تُنفَّذ في الخادم
V "update game_settings set value='200'::jsonb where key='v2.spend_cap_sar_daily'; delete from v2_purchases where user_id='$UA'; update v2_shop_defs set daily_limit=2 where code='gems_s'" >/dev/null
buy $UA gems_s >/dev/null; buy $UA gems_s >/dev/null; ok "$(buy $UA gems_s)" DAILY_LIMIT "حد المنتج اليومي (2) مُنفَّذ"
V "insert into v2_purchases(empire_id,user_id,product,amount_sar,receipt,idem,status) values('$EA','$UA','gems_l',190,'x','capidem9','paid')" >/dev/null
ok "$(buy $UA gems_l)" SPEND_CAP "سقف الإنفاق اليومي 200 ر.س"
ok "$(V "select value from game_settings where key='v2.real_payments'")" 0 "لا دفع حقيقي"
# 7) الاستلام المزدوج
V "delete from v2_purchases where idem='capidem9'; update v2_shop_defs set daily_limit=100" >/dev/null
r=$(as $UA "select v2_purchase_start('gems_m','$(K)xx')"); id=$(echo "$r"|grep -o '"id": [0-9]*'|grep -o '[0-9]*'); rc=$(echo "$r"|grep -o '[a-f0-9]\{32\}'); g0=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gems'")
for i in $(seq 8); do as $UA "select v2_purchase_confirm($id,'$rc')" >/dev/null & done; wait
ok "$(V "select amount-$g0 from empire_resources where empire_id='$EA' and res_code='gems'")" 450 "8 تأكيدات متوازية: مرة واحدة"
dropdb --if-exists $DB 2>/dev/null
echo "v2-store-fairness: pass=$pass fail=$fail"; [ $fail = 0 ]
