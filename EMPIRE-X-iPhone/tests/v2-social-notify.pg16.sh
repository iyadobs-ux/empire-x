#!/usr/bin/env bash
# اختبار الإشعارات والأصدقاء/الرسائل/الحظر بحسابين محليين مستقلين (+ مدير). يعتمد على قاعدة v2t التي يبنيها tests/v2-foundation.pg16.sh (شغّله أولًا).
# كل شيء على PG16 محلي ببيانات اصطناعية. ليس اختبارًا حيًا على Staging.
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
DB=v2n; dropdb --if-exists $DB 2>/dev/null; createdb -T v2t $DB || { echo "شغّل tests/v2-foundation.pg16.sh أولًا (قاعدة v2t)"; exit 2; }
PGOPTIONS='-c client_min_messages=warning' psql -X -q -d $DB -f supabase/migrations/0011_admin_ops.sql >/dev/null 2>&1
PGOPTIONS='-c client_min_messages=warning' psql -X -q -d $DB -f supabase/migrations/0013_admin_business.sql >/dev/null 2>&1
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
U1=11111111-1111-1111-1111-111111111111; U2=22222222-2222-2222-2222-222222222222; U3=33333333-3333-3333-3333-333333333333; U4=44444444-4444-4444-4444-444444444444
SV=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa; CH="dm:$U1:$U2"
for q in "delete from friendships" "delete from messages" "delete from blocks" "delete from notification_reads" "delete from notifications" "delete from reports"; do psql -X -q -d $DB -c "$q" >/dev/null 2>&1; done
# ===== أصدقاء =====
ok "$(as $U1 "select send_friend_request('$U2')" | grep -c ERROR)" 0 "طلب صداقة U1→U2"
ok "$(as $U2 "select count(*) from list_friends('$SV') where rel='incoming'")" 1 "U2 يرى الطلب الوارد"
ok "$(as $U1 "select count(*) from list_friends('$SV') where rel='outgoing'")" 1 "U1 يرى الطلب الصادر"
ok "$(as $U2 "select respond_friend('$U1',true)" | grep -c ERROR)" 0 "قبول الصداقة"
ok "$(as $U1 "select count(*) from list_friends('$SV') where rel='friend'")" 1 "U1 صديق U2"
ok "$(as $U2 "select count(*) from list_friends('$SV') where rel='friend'")" 1 "U2 صديق U1 (تناظر)"
ok "$(as $U1 "select send_friend_request('$U1')" | grep -c ERROR)" 1 "لا صداقة مع النفس"
# ===== رسائل خاصة =====
ok "$(as $U1 "select send_message('$CH','مرحبا يا صديقي','c1',null,'$SV')" | grep -c ERROR)" 0 "إرسال رسالة خاصة"
ok "$(as $U2 "select count(*) from fetch_messages('$CH',null,30)")" 1 "U2 يقرأ الرسالة"
ok "$(as $U3 "select send_message('$CH','تطفل','c2',null,'$SV')" | grep -c NO_ACCESS)" 1 "غير الطرفين لا يكتبون في القناة الخاصة"
ok "$(as $U3 "select count(*) from fetch_messages('$CH',null,30)" | grep -c NO_ACCESS)" 1 "غير الطرفين لا يقرؤون (NO_ACCESS)"
ok "$(as $U1 "select send_message('$CH','مرحبا يا صديقي','c1',null,'$SV')" | grep -c '"dup"')" 1 "idempotency للرسالة (client_id)"
ok "$(as $U1 "select send_message('$CH','زورو http://evil.com','c3',null,'$SV')" | grep -c LINKS_BLOCKED)" 1 "الروابط محجوبة"
# ===== حظر =====
ok "$(as $U2 "select block_user('$U1')" | grep -c ERROR)" 0 "U2 يحظر U1"
ok "$(as $U2 "select count(*) from list_blocks()")" 1 "قائمة الحظر"
ok "$(as $U1 "select send_message('$CH','هل أنت هنا','c4',null,'$SV')" | grep -c BLOCKED)" 1 "المحظور لا يراسل"
ok "$(as $U1 "select send_friend_request('$U2')" | grep -c ERROR)" 1 "المحظور لا يطلب صداقة"
ok "$(as $U2 "select unblock_user('$U1')" | grep -c ERROR)" 0 "رفع الحظر"
ok "$(as $U1 "select send_message('$CH','عدنا','c5',null,'$SV')" | grep -c ERROR)" 0 "المراسلة بعد رفع الحظر"
# ===== إبلاغ =====
MID=$(V "select id from messages where body like 'عدنا%' limit 1")
ok "$(as $U2 "select report_message($MID,'spam','test')" | grep -c ERROR)" 0 "إبلاغ عن رسالة"
ok "$(as $U2 "select report_user('$U1','spam','test')" | grep -c ERROR)" 0 "إبلاغ عن لاعب"
# ===== إزالة صديق =====
ok "$(as $U1 "select remove_friend('$U2')" | grep -c ERROR)" 0 "إزالة صديق"
ok "$(as $U1 "select count(*) from list_friends('$SV') where rel='friend'")" 0 "لا صداقة بعد الإزالة"
# ===== إشعارات: إنشاء/قراءة/إلغاء/موافقة تسويق/انتهاء =====
N1=$(as $U3 "select admin_notify('player','$U1',null,null,'system','عنوان خاص','نص للاعب الأول')")
ok "$([ -n "$N1" ] && echo y)" y "المدير ينشئ إشعارًا لاعبًا: $N1"
N2=$(as $U3 "select admin_notify('server','$U1','$SV',null,'event','حدث للخادم','نص للجميع')")
ok "$(as $U1 "select jsonb_array_length(my_notifications('$SV',50))")" 2 "U1 يرى إشعاره الخاص + إشعار الخادم"
ok "$(as $U2 "select jsonb_array_length(my_notifications('$SV',50))")" 1 "U2 يرى إشعار الخادم فقط (لا خاص U1)"
ok "$(as $U4 "select jsonb_array_length(my_notifications('$SV',50))")" 1 "U4 يرى إشعار الخادم فقط"
ok "$(as $U1 "select (my_notifications('$SV',50)->0->>'read')::boolean")" f "غير مقروء بدايةً"
ok "$(as $U1 "select mark_notifications_read(array[$N1::bigint])" | grep -c ERROR)" 0 "وسم كمقروء"
ok "$(V "select count(*) from notification_reads where user_id='$U1' and notification_id=$N1")" 1 "القراءة محفوظة"
ok "$(as $U2 "select mark_notifications_read(array[$N1::bigint])" | grep -c ERROR)" 0 "وسم إشعار غيره لا يرمي (يُتجاهَل)"
ok "$(as $U2 "select count(*) from jsonb_array_elements(my_notifications('$SV',50)) x where x->>'title'='عنوان خاص'" 2>&1 | tail -1 | grep -c "^0$")" 1 "U2 لا يرى محتوى إشعار U1 الخاص"
as $U3 "select admin_notify('server',null,'$SV',null,'marketing','عرض','تسويقي')" >/dev/null
ok "$(as $U2 "select jsonb_array_length(my_notifications('$SV',50))")" 1 "التسويقي لا يظهر دون موافقة"
as $U2 "select set_notification_prefs(true)" >/dev/null
ok "$(as $U2 "select jsonb_array_length(my_notifications('$SV',50))")" 2 "التسويقي يظهر بعد الموافقة"
ok "$(as $U3 "select admin_cancel_notification($N2::bigint,'اختبار الإلغاء')" | grep -c ERROR)" 0 "إلغاء إشعار"
ok "$(as $U1 "select jsonb_array_length(my_notifications('$SV',50))")" 1 "الملغى يختفي من اللاعبين"
as $U3 "select admin_notify('player','$U4',null,null,'system','منتهٍ','انتهى',now()-interval '2 days',now()-interval '1 day')" >/dev/null
ok "$(as $U4 "select jsonb_array_length(my_notifications('$SV',50))")" 0 "المنتهي لا يظهر"
as $U3 "select admin_notify('player','$U4',null,null,'system','مجدول','لاحقًا',now()+interval '1 day',null)" >/dev/null
ok "$(as $U4 "select jsonb_array_length(my_notifications('$SV',50))")" 0 "المجدول للمستقبل لا يظهر"
ok "$(as $U1 "select admin_notify('player','$U2',null,null,'system','x','y')" | grep -c ERROR)" 1 "اللاعب العادي لا ينشئ إشعارات"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select my_notifications(null,10)" 2>&1 | grep -c "permission denied\|AUTH")" 1 "الزائر لا يقرأ الإشعارات"
dropdb $DB 2>/dev/null
echo "v2-social-notify: pass=$pass fail=$fail"; [ $fail -eq 0 ]
