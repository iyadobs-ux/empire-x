#!/usr/bin/env bash
# الدفعة 3: المباني/البناء/الطوابير/الإنتاج/التخزين/الغياب/حسابان/تزامن — PG16 محلي فقط (بيانات اصطناعية)
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres} SIMDB=${SIMDB:-v2cb}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); echo "PASS $3"; else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
read UA EA < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid limit 1")
read UB EB < <(psql -X -qtA -F' ' -d $DB -c "select uid,eid from sim_bots order by uid offset 1 limit 1")
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
reset_e(){ # $1 eid $2 hq
  V "delete from build_queue where empire_id='$1'; update buildings set level=0 where empire_id='$1' and code<>'hq'; update buildings set level=$2 where empire_id='$1' and code='hq'; update empire_state set hq_level=$2, onboarding_step=9, last_settled_at=now() where empire_id='$1'; update empire_resources set amount=100000000 where empire_id='$1' and res_code in ('gold','wood','stone','iron','food')" >/dev/null; }
finish(){ V "update build_queue set ends_at=now()-interval '1 second' where empire_id='$1' and state='active'; select v2_settle_at('$1', now())" >/dev/null; }
lvl(){ V "select level from buildings where empire_id='$1' and code='$2'"; }

# 1) بناء وتطوير كل مبنى (12) عند قصر 12
reset_e $EA 12
for c in $(psql -X -qtA -d $DB -c "select code from building_defs where enabled and code<>'hq' order by sort"); do
  r=$(as $UA "select v2_build_start('$c','$(K)')"); finish $EA
  l1=$(lvl $EA $c); r2=$(as $UA "select v2_build_start('$c','$(K)')"); finish $EA; l2=$(lvl $EA $c)
  ok "$l1/$l2" "1/2" "بناء ثم تطوير: $c"
done
r=$(as $UA "select v2_build_start('hq','$(K)')"); finish $EA; ok "$(lvl $EA hq)" 13 "تطوير القصر 12→13"
# 2) شروط: قفل القصر، تجاوز القصر، أقصى مستوى
reset_e $EA 1
ok "$(as $UA "select v2_build_start('mine','$(K)')" | grep -o LOCKED_BY_HQ)" LOCKED_BY_HQ "مبنى مقفول بمستوى القصر"
V "update buildings set level=1 where empire_id='$EA' and code='farm'" >/dev/null
ok "$(as $UA "select v2_build_start('farm','$(K)')" | grep -o EXCEEDS_HQ)" EXCEEDS_HQ "المبنى لا يتجاوز مستوى القصر"
reset_e $EA 30; V "update buildings set level=30 where empire_id='$EA' and code='farm'" >/dev/null
ok "$(as $UA "select v2_build_start('farm','$(K)')" | grep -o MAX_LEVEL)" MAX_LEVEL "أقصى مستوى"
# 3) نقص الموارد (كل مورد) + عدم الخصم عند الفشل
reset_e $EA 2; V "update empire_resources set amount=0 where empire_id='$EA' and res_code='gold'" >/dev/null
g0=$(V "select amount from empire_resources where empire_id='$EA' and res_code='wood'")
ok "$(as $UA "select v2_build_start('farm','$(K)')" | grep -o 'INSUFFICIENT_GOLD')" INSUFFICIENT_GOLD "نقص الذهب"
ok "$(V "select amount from empire_resources where empire_id='$EA' and res_code='wood'")" "$g0" "لا خصم جزئي عند الفشل"
V "update empire_resources set amount=100000000 where empire_id='$EA' and res_code='gold'; update empire_resources set amount=0 where empire_id='$EA' and res_code='wood'" >/dev/null
ok "$(as $UA "select v2_build_start('farm','$(K)')" | grep -o 'INSUFFICIENT_WOOD')" INSUFFICIENT_WOOD "نقص الخشب"
# 4) الطابور: قصر 1 ⇒ بلا منتظرين (السلوك السابق)
reset_e $EA 1
as $UA "select v2_build_start('farm','$(K)')" >/dev/null
ok "$(as $UA "select v2_build_start('lumberyard','$(K)')" | grep -o QUEUE_BUSY)" QUEUE_BUSY "قصر 1: طابور واحد فقط"
# قصر 4 ⇒ خانة منتظرة واحدة
reset_e $EA 4
as $UA "select v2_build_start('farm','$(K)')" >/dev/null
g1=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")
R=$(as $UA "select v2_build_start('lumberyard','$(K)')"); ok "$(echo "$R" | grep -c '"queued": true')" 1 "قصر 4: عنصر منتظر"
g2=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'"); ok "$(( g1 > g2 ))" 1 "تُخصم التكلفة عند الإدراج"
ok "$(as $UA "select v2_build_start('quarry','$(K)')" | grep -o QUEUE_BUSY)" QUEUE_BUSY "قصر 4: لا أكثر من منتظر واحد"
ok "$(V "select count(*) filter (where state='active')||'/'||count(*) filter (where state='queued') from build_queue where empire_id='$EA'")" "1/1" "نشط 1 ومنتظر 1"
# ترقية تلقائية للمنتظر بعد انتهاء النشط، بتسلسل صارم
V "update build_queue set ends_at=now()-interval '30 seconds' where empire_id='$EA' and state='active'; select v2_settle_at('$EA', now())" >/dev/null
ok "$(V "select state||':'||(started_at < now())::text from build_queue where empire_id='$EA' and building_code='lumberyard' and state<>'cancelled' limit 1")" "active:true" "المنتظر صار نشطًا عند انتهاء السابق"
ok "$(lvl $EA farm)" 1 "السابق اكتمل"
ok "$(V "select (ends_at > now() - interval '30 seconds' and ends_at - started_at >= interval '2 seconds')::text from build_queue where empire_id='$EA' and building_code='lumberyard' and state='active'")" true "بدء المنتظر من لحظة انتهاء السابق"
finish $EA; ok "$(lvl $EA lumberyard)" 1 "اكتمل المنتظر"
# قصر 8 ⇒ خانتان منتظرتان + مستويات متتالية للمبنى نفسه + الإلغاء
reset_e $EA 8
as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('farm','$(K)')" >/dev/null
ok "$(V "select string_agg(to_level::text||state,',' order by to_level) from build_queue where empire_id='$EA'")" "1active,2queued,3queued" "مستويات متسلسلة لنفس المبنى 1→2→3"
ok "$(as $UA "select v2_build_start('farm','$(K)')" | grep -o QUEUE_BUSY)" QUEUE_BUSY "قصر 8: حد منتظرين=2"
Q=$(V "select id from build_queue where empire_id='$EA' and state='queued' order by to_level desc limit 1"); gold_b=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")
CK=$(K); as $UA "select v2_build_cancel('$Q','$CK')" >/dev/null; gold_a=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")
ok "$(( gold_a > gold_b ))" 1 "إلغاء المنتظر يردّ التكلفة"
ok "$(as $UA "select v2_build_cancel('$Q','$CK')" | grep -c refunded)" 1 "إلغاء مكرر بنفس المفتاح ⇒ نفس النتيجة (idempotent)"
ok "$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")" "$gold_a" "لا ردّ مزدوج"
ok "$(as $UA "select v2_build_cancel('$Q','$(K)')" | grep -o QUEUE_NOT_QUEUED)" QUEUE_NOT_QUEUED "لا إلغاء لعنصر ملغى"
QA=$(V "select id from build_queue where empire_id='$EA' and state='active'"); ok "$(as $UA "select v2_build_cancel('$QA','$(K)')" | grep -o QUEUE_NOT_QUEUED)" QUEUE_NOT_QUEUED "لا إلغاء للنشط"
# 5) idempotency
reset_e $EA 8; KK=$(K); as $UA "select v2_build_start('farm','$KK')" >/dev/null; as $UA "select v2_build_start('farm','$KK')" >/dev/null
ok "$(V "select count(*) from build_queue where empire_id='$EA'")" 1 "تكرار نفس المفتاح لا ينشئ عنصرين"
ok "$(as $UA "select v2_build_start('farm','short')" | grep -o IDEM_REQUIRED)" IDEM_REQUIRED "مفتاح التكرار إلزامي"
# 6) الإنتاج والتخزين والغياب ومنع التلاعب بالوقت
reset_e $EA 5; for c in farm lumberyard quarry mine treasury; do V "update buildings set level=5 where empire_id='$EA' and code='$c'" >/dev/null; done
V "update empire_resources set amount=1000 where empire_id='$EA' and res_code in ('food','wood','stone','iron'); update empire_state set last_settled_at=now()-interval '5 hours' where empire_id='$EA'; select v2_settle_at('$EA', now())" >/dev/null
ok "$(V "select (amount>1000)::text from empire_resources where empire_id='$EA' and res_code='wood'")" true "إنتاج الخشب بعد 5 ساعات غياب"
w5=$(V "select round(amount-1000) from empire_resources where empire_id='$EA' and res_code='wood'")
w_again=$(V "select v2_settle_at('$EA', now()); select round(amount-1000) from empire_resources where empire_id='$EA' and res_code='wood'")
ok "$w_again" "$w5" "لا احتساب مزدوج للإنتاج عند تسوية ثانية في اللحظة نفسها"
V "update empire_resources set amount=1000 where empire_id='$EA' and res_code='wood'; update empire_state set last_settled_at=now()-interval '48 hours' where empire_id='$EA'; select v2_settle_at('$EA', now())" >/dev/null
w48=$(V "select round(amount-1000) from empire_resources where empire_id='$EA' and res_code='wood'")
ok "$(V "select ($w48 < $w5 * 3)::text")" true "سقف الغياب 12 ساعة (48س لا تنتج 48س): $w48 مقابل 5س=$w5"
V "update empire_resources set amount=99999999 where empire_id='$EA' and res_code='wood'; update empire_state set last_settled_at=now()-interval '5 hours' where empire_id='$EA'; select v2_settle_at('$EA', now())" >/dev/null
CAP=$(V "select v2_cap('$EA','wood')"); ok "$(V "select (amount >= 99999999)::text from empire_resources where empire_id='$EA' and res_code='wood'")" true "التخزين لا ينقص رصيدًا فوق السقف (cap=$CAP)"
V "update empire_resources set amount=0 where empire_id='$EA' and res_code='wood'; update empire_state set last_settled_at=now()-interval '12 hours' where empire_id='$EA'; select v2_settle_at('$EA', now())" >/dev/null
ok "$(V "select (amount <= $CAP)::text from empire_resources where empire_id='$EA' and res_code='wood'")" true "الإنتاج لا يتجاوز سقف التخزين"
ok "$(as $UA "select v2_settle_at('$EA', now()+interval '10 days')" | grep -c 'permission denied')" 1 "اللاعب لا يستطيع استدعاء التسوية بوقت من عنده"
V "update empire_state set pop=10000, last_settled_at=now()-interval '3 hours' where empire_id='$EA'; update empire_resources set amount=100 where empire_id='$EA' and res_code='food'; select v2_settle_at('$EA', now())" >/dev/null
ok "$(V "select (amount >= 0)::text from empire_resources where empire_id='$EA' and res_code='food'")" true "استهلاك الغذاء لا يُنزل الرصيد تحت الصفر"
# 7) عودة اللاعب: سلسلة بناء تكتمل أثناء الغياب
reset_e $EA 8; as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('farm','$(K)')" >/dev/null
V "update build_queue set started_at=now()-interval '10 hours', ends_at=now()-interval '9 hours 59 minutes' where empire_id='$EA' and state='active'; update build_queue set dur_s=60 where empire_id='$EA' and state='queued'; update empire_state set last_settled_at=now()-interval '10 hours' where empire_id='$EA'; select v2_settle_at('$EA', now())" >/dev/null
ok "$(lvl $EA farm)" 3 "غياب 10 ساعات: اكتملت سلسلة 3 مستويات"
ok "$(V "select count(*) from build_queue where empire_id='$EA' and state in ('active','queued')")" 0 "لا بقايا في الطابور بعد العودة"
# 8) حسابان مستقلان
reset_e $EA 8; reset_e $EB 8; as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('lumberyard','$(K)')" >/dev/null
QQ=$(V "select id from build_queue where empire_id='$EA' and state='queued' limit 1")
ok "$(as $UB "select count(*) from build_queue where empire_id='$EA'")" 0 "RLS: لا يرى حساب 2 طابور حساب 1"
ok "$(as $UB "select v2_build_cancel('$QQ','$(K)')" | grep -o QUEUE_NOT_QUEUED)" QUEUE_NOT_QUEUED "حساب 2 لا يلغي عنصر حساب 1"
ok "$(as $UB "select v2_speedup('$QQ',5,'$(K)')" | grep -o QUEUE_NOT_ACTIVE)" QUEUE_NOT_ACTIVE "حساب 2 لا يسرّع عنصر حساب 1"
as $UB "select v2_build_start('farm','$(K)')" >/dev/null
ok "$(lvl $EB farm)/$(V "select count(*) from build_queue where empire_id='$EB'")" "0/1" "طابور حساب 2 مستقل"
ok "$(as $UA "update build_queue set ends_at=now() where empire_id='$EA'" | grep -c 'permission denied\|UPDATE 0')" 1 "اللاعب لا يعدّل الطابور مباشرة"
ok "$(as $UA "update buildings set level=30 where empire_id='$EA'" | grep -c 'permission denied\|UPDATE 0')" 1 "اللاعب لا يعدّل المباني مباشرة"
# 9) تزامن: 10 طلبات متوازية، نفس الحساب
reset_e $EA 8; G0=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")
for i in 1 2 3 4 5 6 7 8 9 10; do ( as $UA "select v2_build_start('farm','$(K)')" > /tmp/cb_$i.out 2>&1 ) & done; wait
OKN=$(grep -l '"ok": true' /tmp/cb_*.out | wc -l); BUSY=$(grep -l QUEUE_BUSY /tmp/cb_*.out | wc -l); rm -f /tmp/cb_*.out
ok "$OKN/$BUSY" "3/7" "تزامن 10 طلبات: 3 ناجحة (نشط+2) و7 QUEUE_BUSY"
ok "$(V "select count(*) filter (where state='active')||'/'||count(*) filter (where state='queued')||'/'||count(distinct to_level) from build_queue where empire_id='$EA'")" "1/2/3" "حالة الطابور سليمة بعد التزامن"
ok "$(V "select (sum(x.v::numeric) = $G0 - (select amount from empire_resources where empire_id='$EA' and res_code='gold'))::text from build_queue q, jsonb_each_text(q.cost) x(k,v) where q.empire_id='$EA' and x.k='gold'")" true "الخصم الكلي = مجموع تكاليف الناجحة فقط"
# 10) الدفعة 4: استرداد دقيق، إلغاء متوازٍ، سقف 12س بدقة، سرعة غير صالحة، إلغاء منتصف الطابور
reset_e $EA 8; V "update empire_resources set amount=5000000 where empire_id='$EA' and res_code in ('gold','wood','stone','iron')" >/dev/null
as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('lumberyard','$(K)')" >/dev/null
Q2=$(V "select id from build_queue where empire_id='$EA' and state='queued' limit 1")
BEF=$(V "select string_agg(res_code||'='||round(amount),',' order by res_code) from empire_resources where empire_id='$EA' and res_code in ('gold','wood','stone','iron')")
COST=$(V "select string_agg(key||'='||value,',' order by key) from build_queue q, jsonb_each_text(q.cost) where q.id='$Q2'")
as $UA "select v2_build_cancel('$Q2','$(K)')" >/dev/null
AFT=$(V "select string_agg(res_code||'='||round(amount),',' order by res_code) from empire_resources where empire_id='$EA' and res_code in ('gold','wood','stone','iron')")
D=$(python3 -c "
import sys
b=dict(x.split('=') for x in sys.argv[1].split(','));a=dict(x.split('=') for x in sys.argv[2].split(','));c=dict(x.split('=') for x in sys.argv[3].split(','))
print('OK' if all(abs((float(a[k])-float(b[k]))-float(c.get(k,0)))<=1 for k in b) else 'BAD')
" "$BEF" "$AFT" "$COST")
ok "$D" OK "استرداد دقيق لكل مورد = ما دُفع بالضبط"
# إلغاء متوازٍ لنفس العنصر (5 جلسات، مفاتيح مختلفة): ردّ واحد فقط
reset_e $EA 8; V "update empire_resources set amount=5000000 where empire_id='$EA' and res_code in ('gold','wood','stone','iron')" >/dev/null
as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('lumberyard','$(K)')" >/dev/null
Q3=$(V "select id from build_queue where empire_id='$EA' and state='queued' limit 1"); GB=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'")
for i in 1 2 3 4 5; do ( as $UA "select v2_build_cancel('$Q3','$(K)')" > /tmp/cc_$i.out 2>&1 ) & done; wait
OKC=$(grep -l refunded /tmp/cc_*.out | wc -l); rm -f /tmp/cc_*.out
GA=$(V "select amount from empire_resources where empire_id='$EA' and res_code='gold'"); GC=$(V "select (cost->>'gold')::numeric from build_queue where id='$Q3'")
ok "$OKC" 1 "إلغاء متوازٍ: نجاح واحد فقط"
ok "$(V "select (round($GA - $GB) = round($GC))::text")" true "إلغاء متوازٍ: ردّ واحد بالضبط (لا استرداد مزدوج)"
# سقف الغياب 12س بدقة: إنتاج 48س = إنتاج 12س (±1%)
reset_e $EA 5; for c in farm lumberyard quarry mine treasury; do V "update buildings set level=5 where empire_id='$EA' and code='$c'" >/dev/null; done
prod(){ V "update empire_resources set amount=1000 where empire_id='$EA' and res_code='wood'; update empire_state set last_settled_at=now()-interval '$1 hours', stability=100 where empire_id='$EA'; select v2_settle_at('$EA', now()); select round(amount-1000) from empire_resources where empire_id='$EA' and res_code='wood'"; }
W12=$(prod 12); W48=$(prod 48); W6=$(prod 6)
ok "$(V "select (abs($W48-$W12) <= 0.01*$W12)::text")" true "سقف 12س: إنتاج 48س = إنتاج 12س ($W48 مقابل $W12)"
ok "$(V "select ($W6 > 0 and $W6 < $W12)::text")" true "إنتاج 6س أقل من 12س ($W6)"
# سرعة غير صالحة/استغلال
reset_e $EA 8; as $UA "select v2_build_start('farm','$(K)')" >/dev/null; QA=$(V "select id from build_queue where empire_id='$EA' and state='active'")
for m in 0 -5 1441 99999; do ok "$(as $UA "select v2_speedup('$QA',$m,'$(K)')" | grep -o MINUTES_INVALID)" MINUTES_INVALID "تسريع بدقائق غير صالحة ($m) مرفوض"; done
V "update empire_resources set amount=0 where empire_id='$EA' and res_code='speedup_min'" >/dev/null
ok "$(as $UA "select v2_speedup('$QA',10,'$(K)')" | grep -o INSUFFICIENT_SPEEDUP)" INSUFFICIENT_SPEEDUP "لا تسريع بلا رصيد دقائق"
# إلغاء منتصف الطابور ثم إنهاء النشط: يُرقّى التالي الصحيح بدون فجوة
reset_e $EA 8; V "update empire_resources set amount=5000000 where empire_id='$EA' and res_code in ('gold','wood','stone','iron')" >/dev/null
as $UA "select v2_build_start('farm','$(K)')" >/dev/null; as $UA "select v2_build_start('lumberyard','$(K)')" >/dev/null; as $UA "select v2_build_start('quarry','$(K)')" >/dev/null
QM=$(V "select id from build_queue where empire_id='$EA' and building_code='lumberyard'"); as $UA "select v2_build_cancel('$QM','$(K)')" >/dev/null
finish $EA
ok "$(V "select building_code||':'||state from build_queue where empire_id='$EA' and state in ('active','queued')")" "quarry:active" "بعد إلغاء الأوسط يُرقّى الأخير مباشرة"
ok "$(lvl $EA lumberyard)" 0 "المبنى الملغى لم يُبنَ"
echo "v2-city-build: pass=$pass fail=$fail"; [ $fail = 0 ]
