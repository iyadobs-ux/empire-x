#!/usr/bin/env bash
# 0129 مشاريع حضرية + 0130 توازن + 0131 حماية الهزائم — PG16 محلي فقط
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2b7}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 12")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
# ===== 0130 =====
ok "$(V "select g_out from building_defs where code='lumberyard'")" 1.19 "0130: الخشب ×1.19"
ok "$(V "select g_out from building_defs where code='quarry'")" 1.19 "0130: الحجر ×1.19"
ok "$(V "select g_out from building_defs where code='farm'")" 1.16 "0130: المزرعة لم تتغير"
ok "$(V "select value from game_settings where key='v2.sink_enabled'")" 0 "0130: المصارف/ضريبة الثروة لم تُفعَّل"
ok "$(V "select count(*) from v2_balance_backup_0130")" 2 "0130: نسخة القيم السابقة"
# ===== 0129 =====
ok "$(V "select count(*) from v2_proj_defs where id in ('roads','powergrid','watergrid','schools','hospitals','parks','indzone','malls','tourism','steel','metro')")" 11 "0129: 11 مشروعًا"
ok "$(V "select count(*) from v2_proj_defs where (cost->>'gold') is null and (cost->>'iron') is null")" 0 "0129: كلها بالذهب أو الحديد"
ok "$(V "select count(*) from v2_proj_defs where id in ('steel','metro') and (cost->>'iron')::numeric>=150000")" 2 "0129: مشاريع تمتص فائض الحديد"
U1=$(U 0); E1=$(E 0); V "update empire_state set hq_level=12 where empire_id='$E1'; update empire_resources set amount=10000000 where empire_id='$E1'; delete from v2_projects where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_proj_start('parks','$(K)')" | grep -c '"ok": true\|FINANCING\|RATING')" 1 "0129: بدء مشروع حديقة (أو رفض مالي صريح)"
ok "$(V "select count(*) from v2_projects where empire_id='$E1' and proj='parks'")" 1 "0129: المشروع مسجل (نظام قائم)"
ok "$(as $U1 "select v2_proj_start('roads','$(K)')" | grep -o 'PROJECT_ACTIVE\|ONE_AT_A_TIME\|ALREADY[A-Z_]*\|BUSY[A-Z_]*' | head -1 | wc -l)" 1 "0129: مشروع واحد نشط في الوقت نفسه"
ok "$(V "select count(*) from v2_proj_defs where hq_min > 14")" 0 "0129: لا قفل مستحيل"
# ===== 0131 =====
ok "$(V "select count(*) from game_settings where key in ('v2.protect_pct','v2.shield_h_per_defeat','v2.defeat_window_h','v2.match_min_ratio')")" 4 "0131: الإعدادات"
T=$(E 1); UT=$(U 1)
V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices; insert into v2_troops(empire_id,code,n) select empire_id,'infantry',60000 from empire_state on conflict (empire_id,code) do update set n=60000; update empire_resources set amount=1000000 where res_code in ('gold','wood','stone','iron','food'); update v2_troops set n=0 where empire_id in ('$T','$(E 11)')" >/dev/null 2>&1
V "update game_settings set value='0' where key='v2.match_min_ratio'" >/dev/null
V "update game_settings set value='0' where key='v2.attack_cooldown_min'" >/dev/null
# 1) 20% محمية: النهب ≤ 80% × نسبة 10%
g0=$(V "select amount from empire_resources where empire_id='$T' and res_code='gold'")
r=$(as $U1 "select v2_attack('$T','{\"infantry\":60000}','$(K)')")
g1=$(V "select amount from empire_resources where empire_id='$T' and res_code='gold'")
ok "$(echo "$r" | grep -c battle_id)" 1 "0131: هجوم ناجح تنفيذيًا"
ok "$(echo "d=$g0-$g1; d>=0 && d<=0.08*$g0+1"|bc)" 1 "0131: النهب ≤ 8% (20% محمية)"
# 2) بعد هزيمة واحدة: درع 12 س ⇒ هجوم ثانٍ مرفوض
V "delete from v2_battles" >/dev/null
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 2)','$T',100,10,true,'{}','{}','{}',now()-interval '1 hour' from empires where id='$T'" >/dev/null
ok "$(V "select v2_defeat_shield('$T') > now() + interval '10 hours'")" t "0131: درع بعد هزيمة (≈11 س متبقية)"
ok "$(as $U1 "select v2_attack('$T','{\"infantry\":100}','$(K)')" | grep -o TARGET_SHIELDED)" TARGET_SHIELDED "0131: الهدف المدرَّع مرفوض"
# 3) هزيمتان ⇒ درع 24 س
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 3)','$T',100,10,true,'{}','{}','{}',now()-interval '30 min' from empires where id='$T'" >/dev/null
ok "$(V "select v2_defeat_shield('$T') > now() + interval '23 hours'")" t "0131: درع متدرج (24 س لهزيمتين)"
ok "$(V "select v2_defeat_count('$T')")" 2 "0131: عدد الهزائم 2"
# 4) الدرع يسقط إن هاجم المدافع نفسه
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$T','$(E 4)',1,1,false,'{}','{}','{}',now() from empires where id='$T'" >/dev/null
ok "$(V "select v2_defeat_shield('$T') is null")" t "0131: الدرع يسقط عند هجوم المدافع (منع إساءة الدرع)"
# 5) نفس الجهاز لا يُحتسب
V "delete from v2_battles; insert into v2_devices(user_id,fp_hash) values ('$(U 2)','fpX'),('$UT','fpX')" >/dev/null
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 2)','$T',100,10,true,'{}','{}','{}',now() from empires where id='$T'" >/dev/null
ok "$(V "select v2_defeat_shield('$T') is null")" t "0131: هزيمة من حساب بنفس الجهاز لا تُنتج درعًا"
ok "$(V "select v2_defeat_count('$T')")" 0 "0131: ولا تُحتسب في تقسيم النهب"
# 6) التقسيم: نهب أقل بعد هزائم
V "delete from v2_battles; delete from v2_devices" >/dev/null
ok "$(as $UT "select (v2_protection_state())->>'recent_defeats'")" 0 "0131: واجهة الحالة: 0 هزائم"
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$(E 2)','$T',100,10,true,'{}','{}','{}',now()-interval '47 hours' from empires where id='$T'" >/dev/null
ok "$(as $UT "select (v2_protection_state())->>'loot_pct_next'")" 0.0500 "0131: النهب القادم 5% بعد هزيمة"
ok "$(as $UT "select (v2_protection_state())->>'protected_pct'")" 0.20 "0131: نسبة الحماية 20%"
ok "$(as $UT "select (v2_protection_state())->>'shield_until' is null")" t "0131: لا درع بعد 47 س (انتهى)"
# 7) المطابقة بالقوة
V "delete from v2_battles; update game_settings set value='1000' where key='v2.match_min_ratio'" >/dev/null
ok "$(as $U1 "select v2_attack('$T','{\"infantry\":100}','$(K)')" | grep -o TARGET_TOO_WEAK)" TARGET_TOO_WEAK "0131: هدف أضعف من النسبة مرفوض"
V "update game_settings set value='0' where key='v2.match_min_ratio'" >/dev/null
# 8) تزامن: 8 مهاجمين على هدف واحد ⇒ نجاح واحد فقط ثم TARGET_SHIELDED
V "delete from v2_battles; update empire_state set protection_state='ended'; insert into v2_troops(empire_id,code,n) select empire_id,'infantry',60000 from empire_state on conflict (empire_id,code) do update set n=60000; update v2_troops set n=0 where empire_id='$(E 11)'" >/dev/null
T2=$(E 11); for i in 2 3 4 5 6 7 8 9; do (as $(U $i) "select v2_attack('$T2','{\"infantry\":60000}','$(K)')" >/dev/null) & done; wait
ok "$(V "select count(*) from v2_battles where defender='$T2' and win")" 1 "0131: تزامن 8 مهاجمين ⇒ هزيمة واحدة فقط"
# 9) الصلاحيات
ok "$(as $U1 "select v2_defeat_shield('$T')" | grep -o 'permission denied')" "permission denied" "0131: دوال داخلية غير قابلة للاستدعاء"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_protection_state()" 2>&1 | grep -o 'permission denied' | head -1)" "permission denied" "0131: anon محجوب"
# ===== 0134 شرح المؤشرات =====
ok "$(as $U1 "select (v2_explain())->'stability'->>'value'")" "$(V "select stability from empire_state where empire_id='$E1'")" "0134: قيمة الاستقرار مطابقة للحالة"
ok "$(as $U1 "select jsonb_array_length((v2_explain())->'satisfaction'->'factors') >= 5")" t "0134: عوامل الرضا موجودة"
V "update v2_fin set bud=jsonb_set(bud,'{health}','40') where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select ((v2_explain())->'health'->>'satisfaction_per_h')::numeric > 0")" t "0134: رفع ميزانية الصحة يظهر أثرًا إيجابيًا"
V "update empire_resources set amount=0 where empire_id='$E1' and res_code='food'" >/dev/null
ok "$(as $U1 "select (v2_explain())->'satisfaction'->'factors'->0->>'ar'")" "نقص الغذاء" "0134: سبب نقص الغذاء يظهر"
ok "$(as $U1 "select (v2_explain())->'population'->'factors'->2->>'ar'")" "نقص الغذاء يوقف النمو" "0134: أثر الغذاء على السكان"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select v2_explain()" 2>&1 | grep -o 'permission denied' | head -1)" "permission denied" "0134: anon محجوب"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
