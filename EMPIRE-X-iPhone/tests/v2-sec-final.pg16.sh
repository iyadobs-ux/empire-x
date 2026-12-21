#!/usr/bin/env bash
# تدقيق أمني نهائي (الدفعة 13) على PG16 محلي: v2b8 + 0127..0141 + مسودة 0142. بيانات اصطناعية فقط. لا اتصال خارجي.
# التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-sec-final.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2sf_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
q(){ psql -X -qtA -d ${2:-$DB} -c "$1" 2>&1 | tail -1; }; V(){ q "$1" $DB; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
anon(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role anon" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
sv(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role service_role" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/0140_*.sql supabase/migrations/0141_*.sql; do ap $f >/dev/null; done
# محاكاة صلاحيات Supabase الافتراضية على Staging (anon=SELECT على الجداول، تسلسلات)
V "do \$\$ declare r record; begin for r in select oid::regclass t from pg_class where relnamespace='public'::regnamespace and relkind in('r','v') loop execute format('grant select on %s to anon',r.t); end loop; end \$\$" >/dev/null
ANON_BEFORE=$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind='r' and has_table_privilege('anon',c.oid,'select')")
AUTH_BEFORE=$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and has_function_privilege('authenticated',oid,'execute')")
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 6"); U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
U0=$(U 0);U1=$(U 1);E0=$(E 0);E1=$(E 1);SV0=$(V "select server_id from empires where id='$E0'")
# --- قبل 0142: العيوب مثبتة ---
ok "$(anon "select count(*) from v2_purchases" | grep -c 'permission denied')" 0 "قبل: anon يملك SELECT على الجداول (عيب مثبت)"
BIG=$(python3 -c "import os;print('{\"k\":\"'+os.urandom(45000).hex()+'\"}')")
as $U0 "select log_error('t','$BIG'::jsonb)" >/dev/null; ok "$(V "select max(pg_column_size(context)) > 20000 from error_log")" t "قبل: log_error يقبل سياقًا ضخمًا (عيب مثبت)"
# --- تطبيق 0142 (idempotent) + اختبار ---
ok "$(ap supabase/migrations/0142_v2_security_hardening_DRAFT.sql)" 0 "تطبيق 0142"; ok "$(ap supabase/migrations/0142_v2_security_hardening_DRAFT.sql)" 0 "إعادة تطبيق 0142"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','v','S') and (has_table_privilege('anon',c.oid,'select,insert,update,delete') )")" 0 "بعد: anon بلا أي جدول"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and has_function_privilege('anon',oid,'execute') and proname<>'game_status'")" 0 "anon بلا دوال"
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and has_function_privilege('authenticated',oid,'execute')")" "$((AUTH_BEFORE+2))" "قدرة authenticated: +2 فقط (admin_set_setting بسبب، admin_settings_bounded)"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and prosecdef and not exists(select 1 from unnest(coalesce(proconfig,'{}')) c where c like 'search_path=%')")" 0 "كل SECURITY DEFINER لها search_path"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and prosecdef and has_function_privilege('public',oid,'execute')")" 0 "لا تنفيذ PUBLIC لدوال DEFINER"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity and relname not like 'sim\_%'")" 0 "RLS مفعّل على كل جدول (عدا أدوات المحاكاة المحلية)"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','p') and (has_table_privilege('authenticated',oid,'insert') or has_table_privilege('authenticated',oid,'update') or has_table_privilege('authenticated',oid,'delete') or has_table_privilege('authenticated',oid,'truncate'))")" 0 "authenticated بلا كتابة مباشرة على أي جدول"
# الدوال الداخلية غير قابلة للاستدعاء من اللاعب/anon
ok "$(V "select count(*) from pg_proc where pronamespace='public'::regnamespace and (proname ~ '_core\$' or proname ~ '^v2_guard' or proname in('v2_fx_put','_admin_require','_admin_audit','v2_settle_core','v2_econ_settle')) and proname<>'v2_guard_flow_ro' and (has_function_privilege('authenticated',oid,'execute') or has_function_privilege('anon',oid,'execute'))")" 0 "النوى والمساعدات الداخلية مغلقة"
ok "$(as $U0 "select v2_fx_put('$E0','mod.prod_mult',9,'x',now()+interval '1 day')" | grep -c 'permission denied')" 1 "v2_fx_put مغلقة"
ok "$(as $U0 "select v2_trade_post_core('$E0','iron',5,10)" | grep -c 'permission denied\|does not exist')" 1 "نواة التجارة مغلقة"
# service_role لا يستطيع العبث بسجل التدقيق
ok "$(sv "delete from admin_audit" | grep -c 'permission denied\|ADMIN_AUDIT\|append\|immutable\|not allowed')" 1 "admin_audit غير قابل للحذف"
# --- قراءة بيانات الآخرين ---
for t in empires empire_resources empire_state v2_purchases econ_ledger profiles server_players friendships offers messages v2_treaties v2_battles v2_aid_log build_queue; do
 n=$(as $U0 "select count(*) from $t where false or true" | tail -1); own=$(V "select 0")
done
ok "$(as $U0 "select count(*) from empires where user_id<>'$U0'")" 0 "لا قراءة إمبراطوريات الآخرين"
ok "$(as $U0 "select count(*) from empire_resources where empire_id<>'$E0'")" 0 "لا قراءة موارد الآخرين"
ok "$(as $U0 "select count(*) from profiles where id<>'$U0'")" 0 "لا قراءة ملفات الآخرين"
ok "$(as $U0 "select count(*) from v2_purchases where user_id<>'$U0'")" 0 "لا قراءة مشتريات الآخرين"
ok "$(as $U0 "select count(*) from friendships where a<>'$U0' and b<>'$U0'")" 0 "لا قراءة صداقات الآخرين"
ok "$(as $U0 "select count(*) from offers where from_user<>'$U0' and to_user<>'$U0'")" 0 "لا قراءة عروض الآخرين"
ok "$(as $U0 "select count(*) from messages where channel like 'dm:%' and channel not like '%$U0%'")" 0 "لا قراءة DM الآخرين"
ok "$(as $U0 "select count(*) from econ_ledger where user_id<>'$U0'")" 0 "لا قراءة دفتر الآخرين"
ok "$(as $U0 "select count(*) from v2_econ_state" | grep -c 'permission denied')" 1 "v2_econ_state (0140) مغلق على اللاعب"
ok "$(as $U0 "select count(*) from v2_guard_flow" | grep -c 'permission denied')" 1 "v2_guard_flow مغلق"
ok "$(as $U0 "select count(*) from admin_members" | grep -c 'permission denied')" 1 "admin_members مغلق"
ok "$(as $U0 "select count(*) from admin_audit" | grep -c 'permission denied')" 1 "admin_audit مغلق"
ok "$(as $U0 "select count(*) from admin_invites" | grep -c 'permission denied')" 1 "admin_invites مغلق"
ok "$(as $U0 "update empire_resources set amount=1e9" | grep -c 'permission denied')" 1 "لا كتابة مباشرة"
ok "$(as $U0 "update profiles set is_admin=true where id='$U0'" | grep -c 'permission denied')" 1 "لا ترقية ذاتية is_admin"
ok "$(as $U0 "update profiles set display_name='x', is_admin=true" | grep -c 'permission denied')" 1 "أعمدة profiles محدودة"
# --- الإدارة: كل admin_* و v2_admin_* ترفض غير المشرف ---
bad=0; while IFS='|' read fn args; do r=$(as $U0 "select $fn($args)" | head -1); case "$r" in *ADMIN_ONLY*|*FORBIDDEN*|*NOT_ADMIN*|*AUTH_REQUIRED*|*false*|f|*BAD_INVITE*) ;; *) bad=$((bad+1)); echo "ADMIN-LEAK $fn => $r";; esac
done < <(psql -X -qtA -F'|' -d $DB -c "select p.proname, string_agg(case when t='text'::regtype then quote_literal('valid reason text 123') when t='uuid'::regtype then quote_literal('$U1')||'::uuid' when t in('numeric'::regtype,'integer'::regtype,'bigint'::regtype) then '1' else 'NULL::'||format_type(t,null) end, ',' order by ord) from pg_proc p left join lateral unnest(p.proargtypes::oid[]) with ordinality as a(t,ord) on true where pronamespace='public'::regnamespace and (proname like 'admin\_%' or proname like 'v2\_admin%' or proname='v2_scan_abuse') and has_function_privilege('authenticated',p.oid,'execute') and proname not in('admin_server_save','v2_admin_event_state') group by p.oid,p.proname")
ok $bad 0 "كل دوال الإدارة ترفض غير المشرف"
ok "$(as $U0 "select admin_server_save(null,'x',10,false,null,'open',null,'valid reason text 123')" | grep -c 'FORBIDDEN\|ADMIN_ONLY')" 1 "admin_server_save"
ok "$(as $U0 "select v2_admin_event_state(1,'published','valid reason text')" | grep -c 'FORBIDDEN\|ADMIN_ONLY')" 1 "v2_admin_event_state"
# ترقية مشرف: لا ترقية ذاتية ولا دعوة برتبة أعلى
V "insert into admin_members(user_id,role,active,mfa_required) select '$U1','support',true,false where not exists(select 1 from admin_members where user_id='$U1')" >/dev/null
ok "$(as $U1 "select admin_set_member('$U1','owner',true,'valid reason text 123')" | grep -c 'FORBIDDEN\|SELF_CHANGE\|ESCALATION\|ADMIN_ONLY\|MFA')" 1 "مشرف دعم لا يرقّي نفسه"
V "insert into buildings(empire_id,code,level) select '$E0','market',3 where not exists(select 1 from buildings where empire_id='$E0' and code='market')" >/dev/null; V "update buildings set level=3 where empire_id='$E0' and code='market'" >/dev/null
# --- مدخلات عدائية: لا مكسب للمستدعي، لا خسارة للآخرين ---
snap(){ V "select coalesce(sum(amount),0)::bigint from empire_resources where empire_id='$1'"; }
as $U0 "select v2_snapshot()" >/dev/null; as $U1 "select v2_snapshot()" >/dev/null
hostile(){ b0=$(snap $E0); b1=$(snap $E1); as $U0 "$1" >/dev/null; a0=$(snap $E0); a1=$(snap $E1); [ $((a0-b0)) -gt 500 ] && { echo "GAIN: $1 (+$((a0-b0)))"; return 1; }; [ $((b1-a1)) -gt 500 ] && { echo "VICTIM-LOSS: $1"; return 1; }; return 0; }
H=0; while IFS= read -r c; do hostile "$c" || H=$((H+1)); done <<EOF
select v2_trade_post('iron',-5,10)
select v2_trade_post('iron',5,-10)
select v2_trade_post('iron',9223372036854775807,9223372036854775807)
select v2_trade_post('iron',5,9223372036854775807)
select v2_aid_send('$E1','gold',-100000)
select v2_aid_send('$E1','gold',9223372036854775807)
select v2_aid_send('$E0','gold',100000)
select v2_exchange('gold','iron','NaN'::numeric,'NaN'::numeric,'idem-hostile-01')
select v2_exchange('gold','iron',-1000,1e18,'idem-hostile-02')
select v2_exchange('gold','gold',1000,1e18,'idem-hostile-03')
select v2_exchange('iron','gold',1e30,1e30,'idem-hostile-04')
select v2_bond_issue(-1e9,'idem-hostile-05')
select v2_bond_issue(1e30,'idem-hostile-06')
select v2_bond_issue('NaN'::numeric,'idem-hostile-07')
select v2_rsv_move('gold','out',-1e6,'idem-hostile-08')
select v2_swf_move('out',-1e6,'idem-hostile-09')
select v2_swf_move('in','Infinity'::numeric,'idem-hostile-10')
select v2_gems_speedup(-500)
select v2_gems_speedup(2147483647)
select v2_stk_buy('X',-5,'idem-hostile-11')
select v2_stk_sell('X',-5,'idem-hostile-12')
select v2_train('infantry',-5,'idem-hostile-13')
select v2_train('infantry',2147483647,'idem-hostile-14')
select v2_bank_rate(1e12,'idem-hostile-15')
select v2_budget_set('{"x":-1e9}'::jsonb,5,'idem-hostile-16')
select v2_budget_set('{}'::jsonb,'NaN'::numeric,'idem-hostile-17')
select v2_attack('$E1','{"infantry":-100}'::jsonb,'idem-hostile-18')
select v2_joint_pledge('$E1','{"infantry":-100}'::jsonb,'idem-hostile-19')
select v2_rsv_move('gold','in',1e30,'idem-hostile-20')
EOF
ok $H 0 "مدخلات عدائية (سالب/ضخم/NaN/تجاوز): لا مكسب ولا ضرر للآخرين"
leak=$(as $U0 "select v2_trade_post('iron',5,9223372036854775807)" | grep -ci 'relation\|column "\|pg_catalog\|public\.')
ok "$leak" 0 "لا كشف أسماء جداول/أعمدة في رسائل الخطأ"
as $U1 "select v2_trade_post('iron',5,10)" >/dev/null; OFF=$(V "select id from v2_trade_offers where seller='$E1' and status='open' order by id desc limit 1")
as $U0 "select v2_trade_cancel($OFF)" >/dev/null; ok "$(V "select status from v2_trade_offers where id=$OFF")" open "لا يلغي عرض غيره"
ok "$(as $U0 "select respond_offer('$(V "select gen_random_uuid()")','accept',null)" | grep -c ERROR)" 1 "respond_offer بمعرّف غريب"
ok "$(as $U0 "select claim_gift('$(V "select gen_random_uuid()")')" | grep -c ERROR)" 1 "claim_gift بمعرّف غريب"
ok "$(as $U0 "select v2_purchase_confirm(999999,'x')" | grep -c 'PAYMENTS_DISABLED\|NOT_FOUND')" 1 "تأكيد شراء غير موجود"
R=$(as $U0 "select v2_purchase_start((select code from v2_shop_defs where enabled and daily_limit>0 and not (grants ? 'skin') and not (grants ? 'pass') order by price_sar limit 1),'idem-purchase-001')"); PID=$(echo "$R"|grep -o '"id": [0-9]*'|grep -o '[0-9]*'); RC=$(echo "$R"|grep -o '"receipt": "[^"]*"'|cut -d'"' -f4)
V "update game_settings set value='1' where key='v2.real_payments'" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm(${PID:-0},'$RC')" | grep -c PAYMENTS_DISABLED)" 1 "real_payments=1: التأكيد الذاتي مرفوض"
V "update game_settings set value='0' where key='v2.real_payments'" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm(${PID:-0},'$RC')" | grep -c PAYMENTS_DISABLED)" 1 "Sandbox بلا اشتراك صريح (sandbox_confirm_ok=0): مرفوض"
V "update game_settings set value='1' where key='v2.sandbox_confirm_ok'" >/dev/null
ok "$(as $U0 "select v2_purchase_confirm(${PID:-0},'$RC')" | grep -c '"ok": true')" 1 "Sandbox: يعمل"
ok "$(as $U1 "select v2_purchase_confirm(${PID:-0},'$RC')" | grep -c 'PURCHASE_NOT_FOUND')" 1 "لاعب آخر لا يؤكد شراء غيره"
V "delete from error_log" >/dev/null; as $U0 "select log_error('t','$BIG'::jsonb)" >/dev/null; ok "$(V "select max(pg_column_size(context)) < 5000 from error_log")" t "log_error يقتطع السياق"
Q1="select v2_exchange('gold','iron',100,1e9,'idem-dup-0001')"
as $U0 "$Q1" >/dev/null; G1=$(V "select amount::bigint from empire_resources where empire_id='$E0' and res_code='iron'"); as $U0 "$Q1" >/dev/null; as $U0 "$Q1" >/dev/null
ok "$(V "select amount::bigint from empire_resources where empire_id='$E0' and res_code='iron'")" "$G1" "تكرار idem متتابع: أثر واحد"
for i in 1 2 3 4 5 6 7 8; do as $U0 "select v2_exchange('gold','wood',100,1e9,'idem-dup-0002')" >/dev/null & done; wait
ok "$(V "select count(*) from v2_exchange_log where empire_id='$E0' and to_res='wood'")" 1 "8 متزامنة بنفس idem: سجل واحد"
for i in 1 2 3 4 5 6 7 8; do as $(U 2) "select v2_checkin()" >/dev/null & done; wait
bc=$(V "select count(*) from v2_periodic_claims where empire_id='$(E 2)'"); ok "$([ "${bc:-9}" -le 1 ] && echo y)" y "v2_checkin متزامن: مكافأة واحدة"
UL=$(psql -X -qtA -d $DB -c "select uid from sim_bots order by uid offset 6 limit 31")
for u in $UL; do as $(U 3) "select send_friend_request('$u')" >/dev/null; done
ok "$(as $(U 3) "select send_friend_request('$U1')" | grep -c 'RATE\|TOO_MANY\|LIMIT')" 1 "send_friend_request: حد معدل"
echo "SECFINAL: $pass passed, $fail failed"; [ $fail = 0 ]
