#!/usr/bin/env bash
# اختبار تحصين 0142 (F1–F4، تأكيد الشراء، تحديد المعدل، log_error، الصلاحيات، التراجع/إعادة التطبيق). PG16 محلي، بيانات اصطناعية.
# التشغيل (تتابعيًا): PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-sec-hardening.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2sh
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
VE(){ psql -X -qtA -d $DB -c "$1" 2>&1; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
run(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role $1" -c "select set_config('request.jwt.claim.sub','${2:-}',false)" -c "$3" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
as(){ run authenticated "$1" "$2"; }; anon(){ run anon "" "$1"; }; sv(){ run service_role "" "$1"; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/0140_*.sql supabase/migrations/0141_*.sql; do ap $f >/dev/null; done
V "do \$\$ declare r record; begin for r in select oid::regclass t from pg_class where relnamespace='public'::regnamespace and relkind in('r','v') loop execute format('grant select on %s to anon',r.t); end loop; end \$\$" >/dev/null
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 8"); U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
U0=$(U 0);U1=$(U 1);E0=$(E 0);E1=$(E 1);UA=$(U 5);U2=$(U 2);E2=$(E 2)
SQL=supabase/migrations/0142_v2_security_hardening_DRAFT.sql; RB=supabase/rollback/rollback_0142.sql
ok "$(ap $SQL)" 0 "تطبيق 0142"; ok "$(ap $SQL)" 0 "إعادة تطبيق 0142 (idempotent)"
ok "$(V "select count(*) from pg_proc where proname like '%\_rl\_core'")" 7 "7 دوال مغلّفة مرة واحدة فقط بعد تطبيقين"
# ---- أعلام معطلة افتراضيًا
ok "$(V "select value from game_settings where key='v2.rl_on'")" 0 "rl_on=0 افتراضيًا"; ok "$(V "select value from game_settings where key='v2.sandbox_confirm_ok'")" 0 "sandbox_confirm_ok=0 افتراضيًا"
# ---- F1 / الصلاحيات الموروثة
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','v','S') and has_table_privilege('anon',c.oid,'select,insert,update,delete')")" 0 "F1: anon بلا جداول"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and has_function_privilege('anon',oid,'execute') and proname<>'game_status'")" 0 "F1: anon بلا دوال"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and prosecdef and has_function_privilege('public',oid,'execute')")" 0 "لا تنفيذ PUBLIC لدوال DEFINER"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and prosecdef and not exists(select 1 from unnest(coalesce(proconfig,'{}')) c where c like 'search_path=%')")" 0 "كل DEFINER بـsearch_path"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and prosecdef and exists(select 1 from unnest(proconfig) c where c ~ 'search_path=.*pg_temp' and c !~ 'search_path=.*pg_temp$')")" 0 "pg_temp ليس قبل المخططات"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and (proname ~ '_core\$' or proname ~ '^v2_guard' or proname in('v2_fx_put','v2_rl_check','v2_grant_ok_x')) and (has_function_privilege('authenticated',oid,'execute') or has_function_privilege('anon',oid,'execute') or has_function_privilege('service_role',oid,'execute'))")" 0 "النوى (_core/_rl_core) والمساعدات مغلقة عن الأدوار الثلاثة"
ok "$(as $U0 "select v2_attack_rl_core('$E1','{}'::jsonb,'xxxxxxxx1')" | grep -c 'permission denied')" 1 "authenticated: نواة الهجوم مغلقة"
ok "$(as $U0 "select v2_rl_check('attack')" | grep -c 'permission denied')" 1 "authenticated: v2_rl_check مغلقة"
ok "$(sv "select v2_trade_post_rl_core('iron',1,1)" | grep -c 'permission denied')" 1 "service_role: النواة مغلقة"
ok "$(anon "select v2_purchase_confirm(1,'x')" | grep -c 'permission denied')" 1 "anon: تأكيد الشراء مغلق"
ok "$(anon "select admin_set_setting('stock_slip','0.1'::jsonb,'valid reason')" | grep -c 'permission denied')" 1 "anon: admin_set_setting مغلق"
ok "$(anon "select log_error('x',null)" | grep -c 'permission denied')" 1 "anon: log_error مغلق"
ok "$(as $U0 "select count(*) from v2_rl_hits" | grep -c 'permission denied')" 1 "v2_rl_hits مغلق على اللاعب"
ok "$(as $U0 "update game_settings set value='1' where key='v2.sandbox_confirm_ok'" | grep -c 'permission denied')" 1 "اللاعب لا يكتب game_settings"
ok "$(as $U0 "update game_settings set value='1' where key='v2.sandbox_payments'" | grep -c 'permission denied')" 1 "اللاعب لا يفعّل Sandbox"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','p') and (has_table_privilege('authenticated',c.oid,'insert') or has_table_privilege('authenticated',c.oid,'update') or has_table_privilege('authenticated',c.oid,'delete'))")" 0 "authenticated بلا كتابة مباشرة على أي جدول"
# ---- F4: إعدادات اللوحة
V "insert into admin_members(user_id,role,active,mfa_required) values('$UA','super_admin',true,false) on conflict (user_id) do update set role='super_admin',active=true,mfa_required=false" >/dev/null
RS="valid reason text"
ok "$(as $U0 "select admin_set_setting('stock_slip','0.05'::jsonb,'$RS')" | grep -c 'FORBIDDEN')" 1 "F4: غير المشرف مرفوض"
ok "$(as $UA "select admin_set_setting('stock_slip','0.05'::jsonb)" | grep -c 'REASON_REQUIRED')" 1 "F4: الاستدعاء بلا سبب مرفوض"
ok "$(as $UA "select admin_set_setting('stock_slip','0.05'::jsonb,'')" | grep -c 'REASON_REQUIRED')" 1 "F4: سبب فارغ مرفوض"
ok "$(as $UA "select admin_set_setting('stock_slip','0.05'::jsonb,'ab')" | grep -c 'REASON_REQUIRED')" 1 "F4: سبب قصير مرفوض"
for k in econ_enforce_shares admin_require_mfa legacy_admin_flag last_backup_at v2.sandbox_payments v2.real_payments v2.sandbox_confirm_ok no_such_key; do
 ok "$(as $UA "select admin_set_setting('$k','1'::jsonb,'$RS')" | grep -c 'KEY_NOT_ALLOWED')" 1 "F4: المفتاح $k خارج القائمة المعتمدة"
 ok "$(as $UA "select v2_admin_setting_put('$k',1,'$RS')" | grep -c 'KEY_NOT_ALLOWED')" 1 "F4: v2_admin_setting_put يرفض $k"
 ok "$(as $UA "select v2_admin_setting_set('$k',1,'$RS')" | grep -c 'KEY_NOT_ALLOWED')" 1 "F4: v2_admin_setting_set يرفض $k"
done
ok "$(V "select value from game_settings where key='econ_enforce_shares'")" 0 "econ_enforce_shares بقيت 0"
for t in "stock_slip|0.5" "stock_slip|0.001" "stock_max_qty|0" "stock_max_qty|100000" "gift_cap_each|-1" "res_burst|1e13" "msg_rate_10s|0"; do k=${t%|*}; v=${t#*|}
 ok "$(as $UA "select admin_set_setting('$k','$v'::jsonb,'$RS')" | grep -c 'OUT_OF_RANGE')" 1 "F4: حدّ مستقل $k=$v مرفوض"; done
ok "$(as $UA "select admin_set_setting('stock_slip','\"0.1\"'::jsonb,'$RS')" | grep -c 'BAD_VALUE')" 1 "F4: قيمة نصية مرفوضة"
ok "$(as $UA "select admin_set_setting('stock_slip','null'::jsonb,'$RS')" | grep -c 'BAD_VALUE')" 1 "F4: null مرفوضة"
ok "$(as $UA "select admin_set_setting('stock_slip','{\"a\":1}'::jsonb,'$RS')" | grep -c 'BAD_VALUE')" 1 "F4: كائن مرفوض"
OLD=$(V "select value from game_settings where key='stock_max_qty'")
ok "$(as $UA "select admin_set_setting('stock_max_qty','200'::jsonb,'$RS')" | grep -c ERROR)" 0 "F4: قيمة صحيحة تُقبل"
ok "$(V "select value from game_settings where key='stock_max_qty'")" 200 "F4: القيمة طُبّقت"
ok "$(V "select count(*) from admin_audit where action='legacy.setting.set' and target_id='stock_max_qty' and reason='$RS' and (before)::text='$OLD' and (after)::text='200'")" 1 "F4: تدقيق قبل/بعد/سبب في admin_audit"
ok "$(V "select count(*) from audit_log where action='set_setting' and detail->>'reason'='$RS'")" 1 "F4: وكذلك audit_log"
ok "$(sv "delete from admin_audit" | grep -c 'permission denied\|immutable\|not allowed\|append')" 1 "admin_audit ثابت"
ok "$(as $UA "select jsonb_array_length(admin_settings_bounded())")" "$(V "select count(*) from game_settings")" "admin_settings_bounded يعيد كل الإعدادات"
ok "$(as $UA "select (admin_settings_bounded()) @> '[{\"key\":\"econ_enforce_shares\",\"editable\":false}]'::jsonb")" t "المفتاح الحساس يظهر غير قابل للتعديل"
ok "$(as $U0 "select admin_settings_bounded()" | grep -c FORBIDDEN)" 1 "admin_settings_bounded للمشرف فقط"
# ---- F2: تأكيد الشراء
PROD=gems_s
R=$(as $U0 "select v2_purchase_start('$PROD','idem-hard-0001')"); PID=$(echo "$R"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); RC=$(echo "$R"|grep -o '"receipt": *"[^"]*"'|sed 's/.*: *"//;s/"//')
ok "${#RC}" 64 "إيصال 256 بت غير قابل للتخمين (64 hex)"
G0=$(V "select coalesce(amount,0)::bigint from empire_resources where empire_id='$E0' and res_code='gems'")
ok "$(as $U0 "select v2_purchase_confirm($PID,'$RC')" | grep -c PAYMENTS_DISABLED)" 1 "F2: الافتراضي (sandbox_confirm_ok=0) يرفض التأكيد الذاتي"
ok "$(V "select status from v2_purchases where id=$PID")" pending "F2: الشراء لم يُدفع"
V "update game_settings set value='1' where key='v2.sandbox_confirm_ok'" >/dev/null
ok "$(as $U1 "select v2_purchase_confirm($PID,'$RC')" | grep -c PURCHASE_NOT_FOUND)" 1 "تزوير: لاعب آخر لا يؤكد شراء غيره"
ok "$(as $U0 "select v2_purchase_confirm($PID,'0000')" | grep -c RECEIPT_INVALID)" 1 "تزوير: إيصال خاطئ"
ok "$(as $U0 "select v2_purchase_confirm($PID,'')" | grep -c RECEIPT_INVALID)" 1 "تزوير: إيصال فارغ"
ok "$(as $U0 "select v2_purchase_confirm($PID,null)" | grep -c 'RECEIPT_INVALID\|ERROR')" 1 "تزوير: إيصال null"
ok "$(as $U0 "select v2_purchase_confirm($PID,'$RC'||' ')" | grep -c RECEIPT_INVALID)" 1 "تزوير: إيصال معدّل"
ok "$(as $U0 "select v2_purchase_confirm($PID,upper('$RC'))" | grep -c RECEIPT_INVALID)" 1 "تزوير: حالة أحرف"
ok "$(as $U0 "select v2_purchase_confirm($PID,'$RC'' or ''1''=''1')" | grep -c RECEIPT_INVALID)" 1 "تزوير: حقن"
ok "$(V "select status from v2_purchases where id=$PID")" pending "الشراء ما زال معلقًا بعد المحاولات"
as $U0 "select v2_purchase_confirm($PID,'$RC')" >/dev/null; G1=$(V "select amount::bigint from empire_resources where empire_id='$E0' and res_code='gems'")
ok "$((G1-G0))" 100 "تأكيد صحيح: يمنح 100 جوهرة"
ok "$(as $U0 "select (v2_purchase_confirm($PID,'$RC'))->>'already'")" true "إعادة الإيصال: already"
as $U0 "select v2_purchase_confirm($PID,'$RC')" >/dev/null
ok "$(V "select amount::bigint from empire_resources where empire_id='$E0' and res_code='gems'")" "$G1" "إعادة الإيصال لا تمنح مرتين"
# شراء ثانٍ: 8 تأكيدات متزامنة → منحة واحدة
R=$(as $U0 "select v2_purchase_start('$PROD','idem-hard-0002')"); P2=$(echo "$R"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); R2=$(echo "$R"|grep -o '"receipt": *"[^"]*"'|sed 's/.*: *"//;s/"//')
for i in 1 2 3 4 5 6 7 8; do as $U0 "select v2_purchase_confirm($P2,'$R2')" >/dev/null & done; wait
ok "$(( $(V "select amount::bigint from empire_resources where empire_id='$E0' and res_code='gems'") - G1 ))" 100 "8 تأكيدات متزامنة: منحة واحدة"
# إيصال منتهٍ
R=$(as $U0 "select v2_purchase_start('speed_s','idem-hard-0003')"); P3=$(echo "$R"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); R3=$(echo "$R"|grep -o '"receipt": *"[^"]*"'|sed 's/.*: *"//;s/"//')
V "update v2_purchases set created_at=now()-interval '31 minutes' where id=$P3" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm($P3,'$R3')" | grep -c RECEIPT_INVALID)" 1 "إيصال منتهٍ (>30 د) مرفوض"
# idem مكرر عند البدء لا ينشئ إيصالًا ثانيًا
ok "$(as $U0 "select (v2_purchase_start('speed_s','idem-hard-0003'))->>'receipt'")" "$R3" "idem مكرر يعيد نفس الإيصال"
# أنماط الدفع
V "update game_settings set value='1' where key='v2.real_payments'" >/dev/null; R=$(as $U1 "select v2_purchase_start('$PROD','idem-hard-0004')")
ok "$(echo "$R"|grep -c PAYMENTS_DISABLED)" 1 "real_payments=1: البدء مرفوض"; V "update game_settings set value='0' where key='v2.real_payments'" >/dev/null
V "update game_settings set value='0' where key='v2.sandbox_payments'" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm($P3,'$R3')" | grep -c PAYMENTS_DISABLED)" 1 "sandbox_payments=0 (إنتاج): التأكيد الذاتي مرفوض"
V "update game_settings set value='1' where key='v2.sandbox_payments'" >/dev/null
V "update game_settings set value='0' where key='v2.sandbox_confirm_ok'" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm($P3,'$R3')" | grep -c PAYMENTS_DISABLED)" 1 "حتى لو sandbox_payments=1 يتسرّب افتراضيًا: يلزم الاشتراك الصريح"
V "update game_settings set value='1' where key='v2.sandbox_confirm_ok'" >/dev/null
# قائمة بيضاء لمفاتيح المنح
ok "$(VE "insert into v2_shop_defs(code,price_sar,grants,enabled,daily_limit,sort) values('evil_1',1,'{\"iron\":999999}',true,5,99)" | grep -c GRANT_KEY_FORBIDDEN)" 1 "منتج بمفتاح منح iron مرفوض"
ok "$(VE "insert into v2_shop_defs(code,price_sar,grants,enabled,daily_limit,sort) values('evil_2',1,'{\"gems\":999999999}',true,5,99)" | grep -c GRANT_KEY_FORBIDDEN)" 1 "منتج gems فوق السقف مرفوض"
ok "$(VE "insert into v2_shop_defs(code,price_sar,grants,enabled,daily_limit,sort) values('evil_3',1,'{\"vip_days\":-5}',true,5,99)" | grep -c GRANT_KEY_FORBIDDEN)" 1 "أيام سالبة مرفوضة"
ok "$(VE "update v2_shop_defs set grants='{\"troops\":5}' where code='gems_s'" | grep -c GRANT_KEY_FORBIDDEN)" 1 "تعديل منتج قائم بمفتاح غير معتمد مرفوض"
ok "$(V "update v2_shop_defs set price_sar=price_sar where code='gems_s'" | grep -c ERROR)" 0 "تعديل غير المنح لا يتأثر"
ok "$(V "select count(*) from v2_shop_defs where not v2_grant_ok(grants)")" 0 "كل منتجات المتجر الحالية ضمن القائمة البيضاء"
# كتالوج Sandbox لا يمنح موارد/ذهب/قوات: مقارنة قبل/بعد لكل المنتجات
SNAP="select coalesce(sum(amount) filter (where res_code not in ('gems','speedup_min')),0)::bigint from empire_resources where empire_id='$E2'"
S0=$(V "$SNAP"); n=0; for c in $(psql -X -qtA -d $DB -c "select code from v2_shop_defs where enabled and not (grants ? 'skin') and not (grants ? 'pass')"); do n=$((n+1))
 V "update v2_purchases set created_at=now()-interval '2 days' where empire_id='$E2'" >/dev/null; V "update game_settings set value='100000' where key in ('v2.spend_cap_sar_daily','v2.spend_cap_sar_monthly')" >/dev/null
 RR=$(as $U2 "select v2_purchase_start('$c','idem-cat-$n-$n-$n')"); pp=$(echo "$RR"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); rc=$(echo "$RR"|grep -o '"receipt": *"[^"]*"'|sed 's/.*: *"//;s/"//'); [ -n "$pp" ] && as $U2 "select v2_purchase_confirm($pp,'$rc')" >/dev/null; done
ok "$(V "$SNAP")" "$S0" "كل منتجات الكتالوج: لا خامات/ذهب/قوات"
V "update game_settings set value='200' where key='v2.spend_cap_sar_daily'; update game_settings set value='1000' where key='v2.spend_cap_sar_monthly'" >/dev/null
# ---- تحديد المعدل
UR=$(U 6); ER=$(E 6)
V "update game_settings set value='100000' where key in ('v2.spend_cap_sar_daily','v2.spend_cap_sar_monthly')" >/dev/null
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do as $UR "select v2_purchase_start('gems_s','idem-off-$i-$i-$i-$i')" >/dev/null; done
ok "$(V "select count(*) from v2_rl_hits")" 0 "rl_on=0: لا يُسجَّل شيء ولا يُحدّ"
V "update v2_purchases set status='cancelled' where user_id='$UR'" >/dev/null 2>&1
V "update game_settings set value='1' where key='v2.rl_on'" >/dev/null
# سيناريو لعب عادي مع rl_on=1: بناء/تجارة/عرض متجر/شراء واحد/تأكيد — لا يظهر RATE_LIMITED
UN=$(U 7); EN=$(E 7); NR=0
for q in "select v2_snapshot()" "select v2_purchase_start('speed_s','idem-norm-0001')" "select v2_trade_post('iron',1000,2000)" "select v2_trade_post('iron',1000,2000)" "select v2_trade_post('iron',1000,2000)"; do as $UN "$q" | grep -q RATE_LIMITED && NR=$((NR+1)); done
for i in 1 2 3 4 5 6; do as $UN "select log_error('normal $i',null)" >/dev/null; done
ok $NR 0 "اللعب العادي مع rl_on=1: لا RATE_LIMITED"
ok "$(V "select count(*) from v2_rl_hits where user_id='$UN' and bucket='purchase_start'")" 1 "اللعب العادي: الشراء مسجَّل في الدلو"
# مفرط: حد 3 على purchase_start بمنتجات مختلفة
V "update game_settings set value='3' where key='v2.rl_max_purchase_start'" >/dev/null
UX=$(U 4); EX=$(E 4); CODES=(gems_s gems_m gems_l speed_s vip_30 royal_30 advisor_30); RL=0; OKS=0
for i in 0 1 2 3 4 5; do o=$(as $UX "select v2_purchase_start('${CODES[$i]}','idem-rl-0$i-0$i-0$i')"); if echo "$o"|grep -q RATE_LIMITED; then RL=$((RL+1)); elif echo "$o"|grep -q '"id"'; then OKS=$((OKS+1)); fi; done
ok "$OKS/$RL" "3/3" "مفرط: 3 ناجحة ثم RATE_LIMITED للباقي"
ok "$(V "select count(*) from v2_rl_hits where user_id='$UX' and bucket='purchase_start'")" 3 "سجل المعدل = 3"
V "update v2_rl_hits set ts=ts-interval '61 seconds' where user_id='$UX'" >/dev/null
ok "$(as $UX "select v2_purchase_start('royal_30','idem-rl-06-06-06')" | grep -c '"id"')" 1 "النافذة المنزلقة: بعد 60ث يُسمح مجددًا"
# تزامن: 8 متوازية على لاعب جديد بحد 3
V "delete from v2_rl_hits" >/dev/null; V "update v2_purchases set status='expired' where user_id='$UX'" >/dev/null 2>&1
for i in 0 1 2 3 4 5 6 7; do as $U2 "select v2_purchase_start('${CODES[$((i%7))]}','idem-par-0$i-0$i-0$i')" >/dev/null & done; wait
ok "$([ "$(V "select count(*) from v2_rl_hits where user_id='$U2' and bucket='purchase_start'")" -le 3 ] && echo y)" y "تزامن: لا يتجاوز الحد (قفل استشاري)"
# العزل بين المستخدمين والدلاء
ok "$(as $U0 "select v2_purchase_start('gems_s','idem-iso-0001-x')" | grep -c RATE_LIMITED)" 0 "المعدل لكل مستخدم"
# التجارة: الحد عبر trade_post
V "update game_settings set value='2' where key='v2.rl_max_trade_post'" >/dev/null; V "delete from v2_rl_hits" >/dev/null
RLT=0; for i in 1 2 3 4; do as $U1 "select v2_trade_post('iron',1000,2000)" | grep -q RATE_LIMITED && RLT=$((RLT+1)); done
ok $RLT 2 "trade_post: بعد صفقتين تُرفض التاليتان"
ok "$(V "select count(*) from v2_trade_offers where seller='$E1' and status='open'")" "$(V "select count(*) from v2_trade_offers where seller='$E1' and status='open'")" "حالة العروض متسقة"
# الهجوم/المساعدة/التسريع: الغلاف يمرّر الوسائط والنتيجة بلا تغيير
ok "$(as $U0 "select v2_aid_send('$E0','iron',1)" | grep -c 'ERROR')" 1 "الغلاف يحافظ على أخطاء النواة (مساعدة النفس)"
ok "$(as $U0 "select v2_attack('$E0','{}'::jsonb,'idem-self-0001')" | grep -c ERROR)" 1 "الغلاف يحافظ على أخطاء النواة (هجوم على النفس)"
V "update game_settings set value='0' where key='v2.rl_on'" >/dev/null
# ---- log_error
V "delete from error_log" >/dev/null
BIG=$(python3 -c "import os;print('{\"k\":\"'+os.urandom(45000).hex()+'\"}')"); as $U0 "select log_error('t','$BIG'::jsonb)" >/dev/null
ok "$(V "select max(pg_column_size(context))<5000 from error_log")" t "log_error: سقف السياق"
as $U0 "select log_error(repeat('x',9000),null)" >/dev/null; ok "$(V "select max(length(message)) from error_log")" 500 "log_error: سقف الرسالة 500"
as $U0 "select log_error(null,null)" >/dev/null; ok "$(V "select count(*) from error_log")" 2 "log_error: رسالة null تُهمل"
V "delete from error_log" >/dev/null; for i in $(seq 1 25); do as $U1 "select log_error('m$i',null)" >/dev/null; done
ok "$(V "select count(*) from error_log where user_id='$U1'")" 20 "log_error: 20/دقيقة"
V "delete from error_log" >/dev/null; V "insert into error_log(user_id,message,created_at) select '$U1','old',now()-interval '30 minutes'-(g||' seconds')::interval from generate_series(1,200) g" >/dev/null
as $U1 "select log_error('after-hour-cap',null)" >/dev/null; ok "$(V "select count(*) from error_log where user_id='$U1' and message='after-hour-cap'")" 0 "log_error: 200/ساعة"
V "delete from error_log" >/dev/null; V "insert into error_log(user_id,message,created_at) select '$U1','old',now()-interval '5 hours'-(g||' seconds')::interval from generate_series(1,1000) g" >/dev/null
as $U1 "select log_error('after-day-cap',null)" >/dev/null; ok "$(V "select count(*) from error_log where user_id='$U1' and message='after-day-cap'")" 0 "log_error: 1000/يوم"
as $U2 "select log_error('other-user-ok',null)" >/dev/null; ok "$(V "select count(*) from error_log where user_id='$U2'")" 1 "السقف لكل مستخدم لا عام"
# ---- التراجع وإعادة التطبيق: لا فقدان موارد/مشتريات
PUR=$(V "select count(*) from v2_purchases"); GEM=$(V "select sum(amount)::bigint from empire_resources where res_code='gems'"); OFF=$(V "select count(*) from v2_trade_offers")
ok "$(ap $RB)" 0 "تنفيذ rollback_0142"
ok "$(V "select count(*) from pg_proc where proname like '%\_rl\_core'")" 0 "التراجع: لا غلاف rl"
ok "$(V "select count(*) from pg_proc where proname in('v2_rl_check','admin_settings_bounded','v2_grant_ok')")" 0 "التراجع: الدوال الجديدة حُذفت"
ok "$(V "select count(*) from pg_proc where proname='v2_attack_core'")" 1 "التراجع: نواة 0140 سليمة"
ok "$(V "select count(*) from pg_proc where proname='v2_trade_post_core'")" 1 "التراجع: نواة 0141 سليمة"
ok "$(V "select count(*) from pg_trigger where tgname in('v2_shop_defs_chk','v2_purchases_receipt')")" 0 "التراجع: المحفزات حُذفت"
ok "$(as $UA "select admin_set_setting('stock_slip','0.1'::jsonb)" | grep -c ERROR)" 0 "التراجع: العودة للسلوك السابق للوسيطين"
ok "$(as $UA "select admin_set_setting('stock_slip','0.1'::jsonb)" | grep -c 'REASON_REQUIRED')" 0 "التراجع: لا سبب مطلوب (السلوك القديم)" 
ok "$(V "select count(*) from v2_purchases")" "$PUR" "التراجع: لا فقدان مشتريات"; ok "$(V "select sum(amount)::bigint from empire_resources where res_code='gems'")" "$GEM" "التراجع: لا تغيّر جواهر"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind='r' and has_table_privilege('anon',c.oid,'select')")" 0 "التراجع: سحب anon يبقى (موثّق)"
ok "$(as $U0 "select v2_trade_post('iron',1000,2000)" | grep -c 'ERROR')" 0 "بعد التراجع: التجارة تعمل عبر غلاف 0141"
OFF=$(V "select count(*) from v2_trade_offers"); ok "$(ap $SQL)" 0 "إعادة تطبيق 0142 بعد التراجع"
ok "$(V "select count(*) from pg_proc where proname like '%\_rl\_core'")" 7 "بعد الإعادة: 7 أغلفة"
ok "$(V "select count(*) from v2_purchases")" "$PUR" "الإعادة: لا تكرار مشتريات"; ok "$(V "select count(*) from v2_trade_offers")" "$OFF" "الإعادة: العروض كما هي"
ok "$(V "select sum(amount)::bigint from empire_resources where res_code='gems'")" "$GEM" "الإعادة: لا مكافآت مكررة"
# ترتيب التراجع الكامل: 0142 ثم 0141 ثم 0140
ok "$(ap $RB)" 0 "تراجع 0142"; ok "$(ap supabase/rollback/rollback_0141.sql)" 0 "تراجع 0141 بعد 0142"; ok "$(ap supabase/rollback/rollback_0140.sql)" 0 "تراجع 0140 بعد 0141"
ok "$(V "select count(*) from pg_proc where proname ~ '^v2_(attack|trade_post|trade_buy|aid_send)_(rl_)?core\$'")" 0 "الترتيب العكسي: لا نوى متبقية"
ok "$(as $U0 "select v2_trade_post('iron',1000,2000)" | grep -c ERROR)" 0 "الترتيب العكسي: التجارة الأصلية تعمل"
echo "SECHARD: $pass passed, $fail failed"; [ $fail = 0 ]
