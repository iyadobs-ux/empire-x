#!/usr/bin/env bash
# إغلاق الدفعة 13 النهائي: حزمة البداية الممنوحة فعليًا، تسوية الحديد/التزامن/الغياب الطويل، انعدام الأثر الجانبي بأعلام مغلقة، نافذة الحداثة الموحدة، ترتيبات التراجع.
# PG16 محلي فقط. التشغيل: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-final.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2fin_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
code(){ grep -o '[A-Z][A-Z_]\{5,\}' | head -1; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
M0=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; M1=supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql; R0=supabase/rollback/rollback_0140.sql; R1=supabase/rollback/rollback_0141.sql
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source db $SRC"; exit 1; }
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 14")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
IR(){ V "select amount::bigint from empire_resources where empire_id='$1' and res_code='${2:-iron}'"; }
V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices" >/dev/null
ok "$(ap $M0)" 0 "تطبيق 0140"; ok "$(ap $M1)" 0 "تطبيق 0141"
ON(){ V "update game_settings set value='$2'::jsonb where key='$1'" >/dev/null; }
# ======= 1) حزمة البداية الممنوحة فعليًا =======
ON v2.econ_starter_on 1
grant_case(){ # $1=empire idx  $2=starting iron  -> يطبع الرصيد|الممنوح
  local e=$(E $1); V "delete from v2_econ_state where empire_id='$e'; update empires set created_at=now()-interval '2 days' where id='$e'; update empire_resources set amount=$2 where empire_id='$e' and res_code='iron'; select v2_econ_settle('$e')" >/dev/null
  echo "$(IR $e | cut -d. -f1)|$(V "select starter_iron_granted::bigint from v2_econ_state where empire_id='$e'")"; }
CAP=$(V "select v2_cap('$(E 0)','iron')"); CAP=${CAP%.*}
ok "$(grant_case 0 0)" "10000|10000" "مخزن فارغ: ممنوح 10000 كاملة"
ok "$(grant_case 1 $((CAP-3000)))" "$CAP|3000" "مخزن شبه ممتلئ (سقف-3000): ممنوح 3000 فقط"
ok "$(grant_case 2 $CAP)" "$CAP|0" "مخزن ممتلئ: ممنوح 0 والرصيد كما هو"
ok "$(grant_case 3 $((CAP+50000)))" "$((CAP+50000))|0" "فوق السقف: لا يُخفَّض ولا يُمنح شيء"
ok "$(V "select (starter_granted_at is not null)::int from v2_econ_state where empire_id='$(E 2)'")" 1 "الحالة مسجّلة (لا إعادة منح عند الإفراغ لاحقًا)"
V "update empire_resources set amount=0 where empire_id='$(E 2)' and res_code='iron'; select v2_econ_settle('$(E 2)')" >/dev/null; ok "$(IR $(E 2))" 0 "ممتلئ ثم أُفرغ: لا منح لاحق"
# قفل الحديد يعتمد على الممنوح فعليًا
ok "$(V "select v2_guard_locked_iron('$(E 0)')::bigint")" 10000 "قفل = الممنوح (10000)"
ok "$(V "select v2_guard_locked_iron('$(E 1)')::bigint")" 3000 "قفل = 3000 (الممنوح فعليًا لا 10000)"
ok "$(V "select v2_guard_locked_iron('$(E 2)')::bigint")" 0 "ممتلئ: لا قفل (ممنوح 0)"
ok "$(V "select v2_guard_locked_iron('$(E 3)')::bigint")" 0 "فوق السقف: لا قفل"
V "update v2_econ_state set iron_paid=1200 where empire_id='$(E 1)'" >/dev/null; ok "$(V "select v2_guard_locked_iron('$(E 1)')::bigint")" 1800 "قفل = ممنوح − صيانة مدفوعة"
V "update v2_econ_state set iron_paid=9999 where empire_id='$(E 1)'" >/dev/null; ok "$(V "select v2_guard_locked_iron('$(E 1)')::bigint")" 0 "قفل لا يصبح سالبًا"
# لا مورد يتناقص أو يسالب عبر كل الحالات
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا أرصدة سالبة"
# مخزن بكامل الأنواع: 5 متزامنة على فارغ => مرة واحدة
e=$(E 4); V "delete from v2_econ_state where empire_id='$e'; update empires set created_at=now()-interval '1 day' where id='$e'; update empire_resources set amount=0 where empire_id='$e' and res_code='iron'" >/dev/null
for i in $(seq 10); do (V "select v2_econ_settle('$e')" >/dev/null) & done; wait; ok "$(IR $e)|$(V "select starter_iron_granted from v2_econ_state where empire_id='$e'")" "10000|10000" "10 تسويات متزامنة: منحة واحدة وسجل واحد"
ON v2.econ_starter_on 0
# ======= 2) صيانة الحديد: غياب طويل/12س/تزامن/عبور الشرائح =======
ON v2.econ_iron_on 1
X=$(E 5); V "update buildings set level=0 where empire_id='$X'; update buildings set level=60 where empire_id='$X' and ctid=(select ctid from buildings where empire_id='$X' limit 1); update empires set created_at=now()-interval '60 days' where id='$X'" >/dev/null
st(){ V "delete from v2_econ_state where empire_id='$X'; insert into v2_econ_state(empire_id,iron_settled_at) values('$X', now()-interval '$1'); update empire_resources set amount=$2 where empire_id='$X' and res_code='iron'" >/dev/null; }
PAY12=$(V "select round(40.0*60/24*12)")   # 1200
st '1000 hours' 1000000; V "select v2_econ_settle('$X')" >/dev/null
ok "$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$PAY12" "غياب 1000 ساعة: دفع 12س فقط"
ok "$(V "select (iron_settled_at > now()-interval '1 hour')::int from v2_econ_state where empire_id='$X'")" 1 "الباقي يُعفى والمؤشر عند الحاضر"
V "select v2_econ_settle('$X'); select v2_econ_settle('$X'); select v2_settle_at('$X', now())" >/dev/null
ok "$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$PAY12" "تسويات لاحقة فورية: لا دين متراكم يُسحب"
st '1000 hours' 500; V "select v2_econ_settle('$X')" >/dev/null
ok "$(IR $X)" 0 "رصيد أقل من الكلفة: يُصفَّر لا سالب"; ok "$(V "select round(iron_paid)::int from v2_econ_state where empire_id='$X'")" 500 "المدفوع فعليًا = المتاح فقط"
st '30 hours' 1000000; for i in $(seq 8); do (V "select v2_econ_settle('$X')" >/dev/null) & done; wait
ok "$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$PAY12" "8 تسويات متزامنة: خصم 12س مرة واحدة"
# عبور الشريحة بين تسويتين: الشريحة تُقيَّم عند كل تسوية على مستويات تلك اللحظة
st '5 hours' 1000000; V "select v2_econ_settle('$X')" >/dev/null; A1=$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")
ok "$A1" "$(V "select round(40.0*60/24*5)")" "قبل العبور: شريحة 40 (60 مستوى)"
V "update buildings set level=level+1 where empire_id='$X' and ctid=(select ctid from buildings where empire_id='$X' limit 1); update v2_econ_state set iron_settled_at=now()-interval '5 hours' where empire_id='$X'; update empire_resources set amount=1000000 where empire_id='$X' and res_code='iron'; select v2_econ_settle('$X')" >/dev/null
ok "$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$(V "select round(100.0*61/24*5)")" "بعد العبور (61 مستوى): شريحة 100"
# عبور حد الإعفاء داخل التسوية الطويلة
V "update empires set created_at=now()-interval '14 days 3 hours' where id='$X'; update v2_econ_state set iron_settled_at=now()-interval '40 hours'; update empire_resources set amount=1000000 where empire_id='$X' and res_code='iron'; select v2_econ_settle('$X')" >/dev/null
ok "$(V "select round(1000000-amount) from empire_resources where empire_id='$X' and res_code='iron'")" "$(V "select round(100.0*61/24*3)")" "غياب 40س عبر نهاية الإعفاء قبل 3س: 3 ساعات فقط"
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا سالب"
ON v2.econ_iron_on 0
# ======= 3) أعلام مغلقة = بلا أي أثر جانبي (بصمات md5 لكل الجداول) =======
fp(){ psql -X -qtA -d $DB <<'SQL' | md5sum | cut -c1-12
select string_agg(t||':'||md5(r), ',' order by t) from (
 select 'ally_m' t, coalesce(string_agg(empire_id::text||alliance_id, ',' order by empire_id),'') r from v2_alliance_members union all
 select 'offers', coalesce(string_agg(seller::text||res||n||price_gold||status, ',' order by id),'') from v2_trade_offers union all
 select 'settings', string_agg(key||value::text, ',' order by key) from game_settings union all
 select 'battles', count(*)::text from v2_battles union all
 select 'ally_hist', count(*)::text from v2_ally_history union all
 select 'econ_state', count(*)::text from v2_econ_state union all
 select 'guard_flow', count(*)::text from v2_guard_flow union all
 select 'idem', count(*)::text from v2_idem union all
 select 'aid', count(*)::text from v2_aid_log) z
SQL
}
V "update game_settings set value='0'::jsonb where key ~ '^v2\.(econ_.*_on|guard_.*_on|econ_young_target_on)$'; delete from v2_econ_state; delete from v2_guard_flow; delete from v2_ally_history; delete from v2_battles; delete from v2_trade_offers; delete from v2_alliance_members; delete from v2_alliances" >/dev/null
ok "$(V "select count(*) from game_settings where key ~ '_on\$' and key ~ '^v2\.(econ|guard)' and value<>'0'::jsonb")" 0 "كل أعلام 0140/0141 = 0"
flows(){ local A=$(U 6) B2=$(U 7) EB=$(E 7) EA=$(E 6)
  V "update empires set created_at=now()-interval '90 days'; update empire_resources set amount=1000000 where res_code in ('gold','wood','stone','iron','food'); insert into v2_troops(empire_id,code,n) select empire_id,'infantry',300000 from empire_state on conflict (empire_id,code) do update set n=300000" >/dev/null
  as $A "select v2_ally_create('FL$RANDOM','FLX')" >/dev/null; AL=$(V "select alliance_id from v2_alliance_members where empire_id='$EA'"); as $B2 "select v2_ally_join('$AL')" >/dev/null
  as $B2 "select v2_ally_leave()" >/dev/null; as $A "select v2_ally_leave()" >/dev/null
  as $A "select v2_attack('$EB','{\"infantry\":2000}','$(K)-flowatk')" >/dev/null
  as $B2 "select v2_trade_post('food',100,200)" >/dev/null; as $A "select v2_aid_send('$EB','food',10)" >/dev/null
  for i in 1 2 3; do V "select v2_settle_at('$EA', now()); select v2_settle_at('$EB', now())" >/dev/null; done; }
flows
ok "$(V "select (select count(*) from v2_ally_history)+(select count(*) from v2_econ_state)+(select count(*) from v2_guard_flow)")" 0 "أعلام مغلقة: الجداول الجديدة الثلاثة فارغة بعد انضمام/مغادرة/هجوم/تجارة/مساعدة/تسوية"
ok "$(V "select count(*) from v2_battles")" 1 "الهجوم نفّذ (سلوك ما قبل 0140 محفوظ)"; ok "$(V "select count(*) from v2_trade_offers where seller='$(E 7)'")" 1 "التجارة نفّذت"
# مقارنة مع قاعدة أساس بلا 0140/0141 بنفس التدفق: نفس عدد الصفوف في كل الجداول العامة (عدا الجداول الجديدة الثلاثة) + بصمة md5 للجداول الحتمية
BASE=v2fin_base; dropdb --if-exists $BASE 2>/dev/null; createdb -T $SRC $BASE
# يُستثنى: جداول تُنشأ صفوفها كسولًا عند أول تسوية لإمبراطورية (v2_cabinet,gov,industry,media_levels,morale,secx) — لا علاقة لها بـ0140/0141
rowcounts(){ psql -X -qtA -d $1 -c "select string_agg(t||':'||(xpath('/row/c/text()', query_to_xml('select count(*) c from public.'||quote_ident(t), false, true, '')))[1]::text, ',' order by t) from (select tablename t from pg_tables where schemaname='public' and tablename not in ('v2_econ_state','v2_ally_history','v2_guard_flow','v2_guard_msgs','game_settings','v2_cabinet','v2_gov','v2_industry','v2_media_levels','v2_morale','v2_secx')) q"; }
detfp(){ psql -X -qtA -d $1 -c "select md5(coalesce((select string_agg(empire_id::text||alliance_id,',' order by empire_id) from v2_alliance_members),'')||coalesce((select string_agg(seller::text||res||n||price_gold||status,',' order by seller,res,n) from v2_trade_offers),'')||(select count(*) from v2_battles)||(select count(*) from v2_aid_log))"; }
RC1=$(rowcounts $DB); DF1=$(detfp $DB)
DB0=$DB; DB=$BASE; V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices" >/dev/null; flows; RC2=$(rowcounts $BASE); DF2=$(detfp $BASE); DB=$DB0
[ "$RC1" != "$RC2" ] && diff <(echo "$RC1" | tr , "\n") <(echo "$RC2" | tr , "\n") | head -40
ok "$RC1" "$RC2" "عدد صفوف كل الجداول العامة مطابق لقاعدة بلا 0140/0141 بعد نفس التدفق"
ok "$DF1" "$DF2" "بصمة md5 (عضويات/عروض/معارك/مساعدات) مطابقة"
# ======= 4) نافذة الحداثة الموحدة =======
ok "$(V "select count(*) from game_settings where key in ('v2.guard_young_days','v2.econ_young_target_days')")" 0 "لا مفتاحان قديمان"
ok "$(V "select value from game_settings where key='v2.young_days'")" 28 "v2.young_days=28 مفتاح واحد"
ok "$(V "select value from game_settings where key='v2.econ_starter_days'")|$(V "select value from game_settings where key='v2.econ_iron_exempt_days'")|$(V "select value from game_settings where key='v2.guard_lock_days'")" "14|14|14" "نوافذ الحزمة/الإعفاء/القفل = 14 منفصلة"
V "update empires set created_at=now()-interval '27 days' where id='$(E 8)'" >/dev/null; ok "$(V "select v2_guard_young('$(E 8)')")" young "حارس: عمر 27د = حديث"
V "update empires set created_at=now()-interval '29 days' where id='$(E 8)'" >/dev/null; ok "$(V "select coalesce(v2_guard_young('$(E 8)'),'null')")" null "حارس: عمر 29د = ناضج"
ON v2.young_days 10; V "update empires set created_at=now()-interval '12 days' where id='$(E 8)'" >/dev/null; ok "$(V "select coalesce(v2_guard_young('$(E 8)'),'null')")" null "تغيير المفتاح الواحد يغيّر الحارس"
ON v2.young_days 28
# ======= 5) ترتيبات التراجع/إعادة التطبيق: لا منح مكرر ولا فقد موارد =======
ON v2.econ_starter_on 1
N=$(E 9); V "delete from v2_econ_state where empire_id='$N'; update empires set created_at=now()-interval '3 days' where id='$N'; update empire_resources set amount=0 where empire_id='$N' and res_code='iron'; select v2_econ_settle('$N')" >/dev/null
ok "$(IR $N)" 10000 "منحة قبل التراجع"
snap(){ V "select md5(string_agg(empire_id::text||res_code||amount::text, ',' order by empire_id, res_code)) from empire_resources"; }
S0=$(snap)
ok "$(ap $R1)" 0 "تراجع 0141 فقط"; ok "$(snap)" "$S0" "تراجع 0141: الموارد بلا تغيّر"
ok "$(ap $R0)" 0 "ثم تراجع 0140"; ok "$(snap)" "$S0" "تراجع 0140: الموارد بلا تغيّر"
ok "$(V "select count(*) from game_settings where key='v2.young_days'")" 0 "مفتاح مشترك محذوف عند غياب الاثنين"
ok "$(ap $M0)" 0 "0140 فقط"; ok "$(ap $M1)" 0 "ثم 0141"
ON v2.econ_starter_on 1; V "select v2_econ_settle('$N')" >/dev/null; ok "$(IR $N)" 10000 "إعادة تطبيق: لا منحة ثانية"
ok "$(V "select starter_iron_granted from v2_econ_state where empire_id='$N'")" 10000 "الممنوح فعليًا باقٍ بعد التراجع"
ok "$(ap $R0)" 0 "تراجع 0140 أولًا (ترتيب معكوس)"; ok "$(V "select count(*) from game_settings where key='v2.young_days'")" 1 "المفتاح المشترك باقٍ (0141 مطبّق)"
ok "$(ap $R1)" 0 "ثم تراجع 0141"; ok "$(snap)" "$S0" "الموارد بلا تغيّر بعد كل الترتيبات"
ok "$(ap $M1)" 0 "0141 فقط"; ok "$(ap $M0)" 0 "ثم 0140"
ok "$(V "select count(*) from game_settings where key='v2.young_days'")" 1 "المفتاح موجود"
ON v2.econ_starter_on 1; V "select v2_econ_settle('$N')" >/dev/null; ok "$(IR $N)" 10000 "0141 ثم 0140: لا منحة ثانية"
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا سالب"
ok "$(V "select count(*) from pg_proc where proname in ('v2_attack','v2_attack_core','v2_trade_post','v2_trade_post_core','v2_trade_buy_core','v2_aid_send_core')")" 6 "الدوال والنوى سليمة"
dropdb --if-exists $BASE 2>/dev/null
echo "v2-econ-final: pass=$pass fail=$fail"; [ $fail = 0 ]
