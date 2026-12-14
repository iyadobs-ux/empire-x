#!/usr/bin/env bash
# 0133 الإشعارات + الدعم — PG16 محلي فقط
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2ns}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
read UA EA < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid limit 1")
read UB EB < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid offset 1 limit 1")
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
V "delete from notifications" >/dev/null
# إشعار البناء
V "insert into build_queue(empire_id,building_code,from_level,to_level,started_at,ends_at,state) values('$EA','farm',1,2,now(),now(),'active')" >/dev/null
V "update build_queue set state='done' where empire_id='$EA' and state='active'" >/dev/null
ok "$(V "select count(*) from notifications where user_id='$UA' and cat='build'")" 1 "إشعار اكتمال البناء"
# هجوم
V "insert into v2_battles(server_id,attacker,defender,att_power,def_power,win,loot,att_loss,def_loss,at) select server_id,'$EB','$EA',1,1,true,'{}','{}','{}',now() from empires where id='$EA'" >/dev/null
ok "$(V "select count(*) from notifications where user_id='$UA' and cat='attack'")" 1 "إشعار الهجوم للمدافع"
ok "$(V "select count(*) from notifications where user_id='$UB'")" 0 "المهاجم لا يستلم إشعار الضحية"
# بحث
V "insert into v2_rsch(empire_id,track,level) values('$EA','agri',0) on conflict do nothing; update v2_rsch set level=1 where empire_id='$EA' and track='agri'" >/dev/null
ok "$(V "select count(*) from notifications where user_id='$UA' and cat='research'")" 1 "إشعار اكتمال البحث"
# تجارة
V "insert into v2_trade_offers(server_id,seller,res,n,price_gold,status) select server_id,'$EA','wood',10,10,'open' from empires where id='$EA'; update v2_trade_offers set status='sold' where seller='$EA'" >/dev/null
ok "$(V "select count(*) from notifications where user_id='$UA' and cat='trade'")" 1 "إشعار التجارة"
# القائمة والفئات
ok "$(as $UA "select jsonb_array_length(v2_notifications())")" 4 "القائمة: 4"
ok "$(as $UA "select jsonb_array_length(v2_notifications('attack'))")" 1 "تصفية بالفئة"
ok "$(as $UA "select v2_notif_count()")" 4 "غير المقروء 4"
ok "$(as $UB "select jsonb_array_length(v2_notifications())")" 0 "عزل: حساب آخر لا يرى إشعاراتي"
# قراءة
ids=$(V "select array_agg(id) from notifications where user_id='$UA' and cat='build'"); as $UA "select mark_notifications_read('$ids'::bigint[])" >/dev/null
ok "$(as $UA "select v2_notif_count()")" 3 "بعد القراءة: 3"
ok "$(as $UA "select jsonb_array_length(v2_notifications(null,true))")" 3 "غير المقروء فقط"
# كتم فئة
ok "$(as $UA "select jsonb_array_length((v2_notif_prefs(array['trade']))->'muted')")" 1 "كتم فئة"
ok "$(as $UA "select jsonb_array_length(v2_notifications())")" 3 "الفئة المكتومة تختفي"
ok "$(as $UA "select v2_notif_prefs(array['bogus'])" | grep -o BAD_VALUE)" BAD_VALUE "فئة غير معروفة مرفوضة"
as $UA "select v2_notif_prefs(array[]::text[])" >/dev/null
# حذف
ids=$(V "select array_agg(id) from notifications where user_id='$UA' and cat='trade'"); ok "$(as $UA "select v2_notif_delete('$ids'::bigint[])")" 1 "حذف إشعار"
ok "$(as $UA "select jsonb_array_length(v2_notifications())")" 3 "اختفى بعد الحذف"
ids=$(V "select array_agg(id) from notifications where user_id='$UA' and cat='attack'"); ok "$(as $UB "select v2_notif_delete('$ids'::bigint[])")" 0 "لا يحذف إشعار غيره"
ok "$(as $UA "select jsonb_array_length(v2_notifications())")" 3 "إشعاراتي سليمة"
ok "$(as $UA "select v2_notif_delete(array(select generate_series(1,300))::bigint[])" | grep -o BAD_VALUE)" BAD_VALUE "حد الحذف 200"
# الدعم
r=$(as $UA "select player_ticket_create2('bug','مشكلة في البناء','لا يعمل زر البناء','high')"); T=$(echo $r | grep -o '"id": [0-9]*' | grep -o '[0-9]*')
ok "$(V "select priority from tickets where id=$T")" high "أولوية عند الإنشاء"
ok "$(as $UA "select player_ticket_create2('bug','مشكلة ثانية','وصف المشكلة','urgent')" | grep -o BAD_VALUE)" BAD_VALUE "urgent للموظفين فقط"
ok "$(as $UA "select player_ticket_close($T)" | grep -c ERROR)" 0 "إغلاق من اللاعب"
ok "$(V "select status from tickets where id=$T")" closed "الحالة: مغلقة"
ok "$(as $UA "select player_ticket_reply($T,'رد بعد الإغلاق')" | grep -o NOT_FOUND)" NOT_FOUND "لا رد على تذكرة مغلقة"
ok "$(as $UA "select player_ticket_reopen($T)" | grep -c ERROR)" 0 "إعادة فتح"
ok "$(V "select status from tickets where id=$T")" open "الحالة: مفتوحة"
ok "$(as $UB "select player_ticket_close($T)" | grep -o NOT_FOUND)" NOT_FOUND "حساب آخر لا يغلق تذكرتي"
ok "$(as $UB "select player_ticket_reopen($T)" | grep -o NOT_FOUND)" NOT_FOUND "ولا يعيد فتحها"
ok "$(as $UA "select player_ticket_reopen($T)" | grep -o NOT_CLOSED)" NOT_CLOSED "لا إعادة فتح لمفتوحة"
for i in 1 2 3; do as $UA "select player_ticket_close($T)" >/dev/null; as $UA "select player_ticket_reopen($T)" >/dev/null; done
as $UA "select player_ticket_close($T)" >/dev/null
ok "$(as $UA "select player_ticket_reopen($T)" | grep -o REOPEN_LIMIT)" REOPEN_LIMIT "حد إعادة الفتح 3"
V "update tickets set status='closed', updated_at=now()-interval '8 days' where id=$T" >/dev/null
V "delete from ticket_messages where body='[reopen]'" >/dev/null
ok "$(as $UA "select player_ticket_reopen($T)" | grep -o REOPEN_WINDOW)" REOPEN_WINDOW "نافذة إعادة الفتح 7 أيام"
ok "$(as $UA "select jsonb_array_length(player_tickets())")" 1 "قائمة تذاكري"
ok "$(as $UB "select jsonb_array_length(player_tickets())")" 0 "عزل التذاكر"
ok "$(as $UA "select player_ticket_create2('bug','س','x','normal')" | grep -o BAD_TEXT)" BAD_TEXT "نص قصير مرفوض"
echo "pass=$pass fail=$fail"; [ $fail = 0 ]
