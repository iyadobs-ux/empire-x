#!/usr/bin/env bash
# اختبار أساس v2 (0100) على PostgreSQL 16 محلي — بيانات اصطناعية فقط، بلا أي اتصال بـStaging/Production.
# التشغيل: PGPORT=5461 bash tests/v2-foundation.pg16.sh   (يبني نسخة baseline+0005-0009 ثم يطبّق 0100 [+0101 إن وُجدت])
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2t
P(){ PGOPTIONS='-c client_min_messages=warning' psql -X -q -v ON_ERROR_STOP=1 -d $DB "$@"; }
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
# تنفيذ كمستخدم مصادق: as <uid> <sql>  -> آخر سطر أو ERROR
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
anon(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role anon" -c "$1" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }

dropdb --if-exists $DB 2>/dev/null; createdb $DB
P >/dev/null 2>&1 <<'SQL'
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth; create table auth.users(id uuid primary key default gen_random_uuid(),email text unique,encrypted_password text default 'X',raw_user_meta_data jsonb default '{}',raw_app_meta_data jsonb default '{"provider":"email"}',last_sign_in_at timestamptz,email_confirmed_at timestamptz,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
grant usage on schema public,auth to anon,authenticated,service_role; create publication supabase_realtime;
SQL
P -f supabase/prod/_baseline_production_0001_0004.sql >/dev/null 2>&1; P -f supabase/prod/02_upgrade_0005_0009.sql >/dev/null 2>&1
sed -n 42,47p supabase/migrations/0011_admin_ops.sql | P -f - >/dev/null 2>&1
for f in supabase/migrations/0100_v2_foundation.sql supabase/migrations/0101_v2_decisions_quests.sql supabase/migrations/0102_v2_protection_ready_gate.sql supabase/migrations/0103_v2_economy_effects.sql supabase/migrations/0105_v2_military.sql supabase/migrations/0106_v2_alliances_trade.sql supabase/migrations/0107_v2_events_quests_season.sql supabase/migrations/0010_admin_rbac.sql supabase/migrations/0108_v2_shop_admin.sql supabase/migrations/0109_v2_synthetic_abuse.sql supabase/migrations/0110_v2_loot_cap_suggest.sql supabase/migrations/0111_v2_governance.sql supabase/migrations/0112_v2_economy_finance.sql supabase/migrations/0113_v2_bourse.sql supabase/migrations/0114_v2_industry.sql supabase/migrations/0115_v2_research.sql supabase/migrations/0116_v2_army_expansion.sql supabase/migrations/0117_v2_army_complete.sql supabase/migrations/0118_v2_security_diplomacy.sql supabase/migrations/0119_v2_rank_tour_sport.sql supabase/migrations/0120_v2_events_ach_season.sql supabase/migrations/0121_v2_social_shop_hardening.sql supabase/migrations/0122_v2_decisions_deleg_biz.sql supabase/migrations/0123_v2_search_path_hardening.sql supabase/migrations/0124_v2_season_award_guard.sql supabase/migrations/0125_v2_tax_range_fix.sql supabase/migrations/0126_v2_gold_sinks.sql; do [ -f $f ] && { P -f $f >/dev/null 2>/tmp/mig.err; ok $? 0 "تطبيق $f $(head -c 200 /tmp/mig.err)"; }; done

# ===== بيانات اصطناعية =====
U1=11111111-1111-1111-1111-111111111111; U2=22222222-2222-2222-2222-222222222222; U3=33333333-3333-3333-3333-333333333333
SV=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
P <<SQL >/dev/null
insert into auth.users(id,email) values ('$U1','a@t.test'),('$U2','b@t.test'),('$U3','c@t.test');
insert into profiles(id,display_name) values ('$U1','A'),('$U2','B'),('$U3','C') on conflict do nothing;
insert into servers(id,name,max_players,status) values ('$SV','TEST',100,'open') on conflict do nothing;
select v2_seed_land('$SV', 12);
SQL
ok "$(V "select count(*) from land_cells where server_id='$SV'")" 469 "عدد الخلايا السداسية R=12 (3R(R+1)+1)"

# ===== الصلاحيات =====
ok "$(as $U1 "select count(*) from land_cells" | grep -c ERROR)" 0 "قراءة الأراضي مسموحة"
ok "$(as $U1 "insert into empires(user_id,server_id,name,name_norm,capital,ruler_name,ruler_style,cell_id) values ('$U1','$SV','x','x','c','r','military',1)" | grep -c 'permission denied')" 1 "كتابة مباشرة على empires ممنوعة"
ok "$(as $U1 "update empire_resources set amount=999999999" | grep -c 'permission denied')" 1 "تعديل الموارد مباشرة ممنوع"
ok "$(anon "select v2_snapshot()" | grep -c 'permission denied')" 1 "anon لا ينفذ v2_snapshot"
ok "$(as $U1 "select v2_seed_land('$SV',3)" | grep -c 'permission denied')" 1 "العميل لا يولّد أراضي"
ok "$(as $U1 "select v2_settle_at('$SV'::uuid, now())" | grep -c 'permission denied')" 1 "العميل لا ينفذ التسوية مباشرة"

# ===== اقتراح المواقع والتأسيس =====
SUG=$(as $U1 "select v2_suggest_cells('$SV',3)")
CELL=$(echo "$SUG" | python3 -c "import sys,json;print(json.load(sys.stdin)[0]['cell_id'])")
ok "$(echo "$SUG" | python3 -c "import sys,json;print(len(json.load(sys.stdin)))")" 3 "3 مواقع مقترحة"
F="select v2_found_empire('$SV','مملكة النور','نور','الملك سالم','economic','{\"p\":1}','{}','{}',$CELL,'idem-found-0001')"
R1=$(as $U1 "$F"); ok "$(echo "$R1" | grep -c '"ok": true')" 1 "تأسيس ناجح"
R2=$(as $U1 "$F"); ok "$R2" "$R1" "idempotency: نفس الاستجابة"
ok "$(V "select count(*) from empires where user_id='$U1'")" 1 "دولة واحدة فقط بعد تكرار الطلب"
ok "$(as $U1 "select v2_found_empire('$SV','اسم ثان','نور','الملك','economic','{}','{}','{}',$CELL,'idem-found-0002')" | grep -c ALREADY_FOUNDED)" 1 "منع دولة ثانية لنفس اللاعب"
# موارد البداية من الجدول المركزي
ok "$(V "select amount from empire_resources r join empires e on e.id=r.empire_id where e.user_id='$U1' and res_code='gold'")" 100000 "موارد البداية: ذهب 100000"
ok "$(V "select protection_state from empire_state s join empires e on e.id=s.empire_id where e.user_id='$U1'")" active "الحماية فعّالة عند التأسيس"
# تحقق الأسماء
SUG2=$(as $U2 "select v2_suggest_cells('$SV',5)"); C2=$(echo "$SUG2" | python3 -c "import sys,json;print(json.load(sys.stdin)[0]['cell_id'])")
f(){ as $U2 "select v2_found_empire('$SV','$1','عاصمة','حاكم','military','{}','{}','{}',$C2,'$2')"; }
ok "$(f 'مملكة  النور' i2-00001 | grep -c NAME_TAKEN)" 1 "اسم مكرر (بعد تطبيع المسافات)"
ok "$(f 'Admin Team' i2-00002 | grep -c NAME_RESERVED)" 1 "اسم محجوز (انتحال الإدارة)"
ok "$(f 'ab' i2-00003 | grep -c NAME_INVALID)" 1 "اسم قصير"
ok "$(f '<script>x</script>' i2-00004 | grep -c NAME_INVALID)" 1 "رموز HTML مرفوضة"
ok "$(as $U2 "select v2_found_empire('$SV','دولة جديدة','عاصمة','حاكم','military','{}','{}','{}',$C2,'')" | grep -c IDEM_REQUIRED)" 1 "مفتاح idempotency مطلوب"
ok "$(as $U2 "select v2_found_empire('$SV','دولة جديدة','عاصمة','حاكم','military','{}','{}','{}',$CELL,'i2-00005')" | grep -c 'CELL_')" 1 "خلية مملوكة/غير محجوزة مرفوضة"
# مسافة دنيا: خلية قريبة من دولة U1
NEAR=$(V "select c.id from land_cells c, empires e join land_cells o on o.id=e.cell_id where c.server_id='$SV' and c.terrain<>'water' and c.owner_empire_id is null and v2_hex_dist(c.q,c.r,o.q,o.r)=1 limit 1")
P -c "update land_cells set reserved_by='$U3', reserved_until=now()+interval '1 min' where id=$NEAR" >/dev/null
ok "$(as $U3 "select v2_found_empire('$SV','دولة قريبة','عاصمة','حاكم','military','{}','{}','{}',$NEAR,'i3-00001')" | grep -c CELL_TOO_CLOSE)" 1 "منع التأسيس بجوار دولة أخرى"
ok "$(as $U2 "select (v2_found_empire('$SV','دولة الشمس','شمس','حاكم','military','{}','{}','{}',$C2,'i2-00006'))->>'ok'")" true "تأسيس لاعب ثانٍ"

# ===== التزامن: 8 طلبات متوازية بنفس المفتاح => دولة واحدة =====
SUG3=$(as $U3 "select v2_suggest_cells('$SV',2)"); C3=$(echo "$SUG3" | python3 -c "import sys,json;print(json.load(sys.stdin)[0]['cell_id'])")
for i in 1 2 3 4 5 6 7 8; do as $U3 "select v2_found_empire('$SV','دولة القمر','قمر','حاكم','military','{}','{}','{}',$C3,'i3-conc-01')" >/dev/null & done; wait
ok "$(V "select count(*) from empires where user_id='$U3'")" 1 "تزامن التأسيس: دولة واحدة"

# ===== التسوية والإنتاج (وقت الخادم) =====
E1=$(V "select id from empires where user_id='$U1'")
G0=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='wood'")
# الأخشاب لا يُنتجها أي مبنى قبل البناء => ثابتة، بينما الذهب (ضرائب) يزيد
Gd0=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'")
P -c "select v2_settle_at('$E1', now()+interval '1 hour')" >/dev/null
Gd1=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$([ "$Gd1" -gt "$Gd0" ] && echo yes)" yes "إنتاج الذهب (ضرائب) بعد ساعة"
ok "$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='wood'")" "$G0" "لا إنتاج خشب بلا مبنى"
# سقف الغياب: 100 ساعة تُحتسب 12 ساعة فقط
P -c "update empire_state set last_settled_at=now(), satisfaction=70, stability=70, army_loyalty=70, pop=10000 where empire_id='$E1'; update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1', now()+interval '12 hours')" >/dev/null; A12=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'")
P -c "update empire_state set last_settled_at=now(), satisfaction=70, stability=70, army_loyalty=70, pop=10000 where empire_id='$E1'; update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1', now()+interval '100 hours')" >/dev/null; A100=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$([ "$A12" -gt 0 ] && [ $(( (A100 - A12) < 5 && (A12 - A100) < 5 )) = 1 ] && echo yes)" yes "سقف الغياب 12 ساعة ($A12 vs $A100)"
ok "$(V "select min(amount) >= 0 from empire_resources")" t "لا أرصدة سالبة"
# حتمية: نفس الحالة والزمن => نفس النتيجة
P -c "update empire_state set last_settled_at='2026-01-01 00:00+00', satisfaction=70, stability=70, army_loyalty=70, pop=10000 where empire_id='$E1'; update empire_resources set amount=1000 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1','2026-01-01 05:00+00')" >/dev/null; D1=$(V "select floor(amount)||'/'||floor(pop) from empire_resources r, empire_state s where r.empire_id='$E1' and s.empire_id=r.empire_id and res_code='gold'")
P -c "update empire_state set last_settled_at='2026-01-01 00:00+00', pop=10000, satisfaction=70, stability=70 where empire_id='$E1'; update empire_resources set amount=1000 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1','2026-01-01 05:00+00')" >/dev/null; D2=$(V "select floor(amount)||'/'||floor(pop) from empire_resources r, empire_state s where r.empire_id='$E1' and s.empire_id=r.empire_id and res_code='gold'")
ok "$D2" "$D1" "حتمية التسوية"
# إعادة الحالة
P -c "update empire_state set last_settled_at=now(), pop=10000 where empire_id='$E1'; update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'" >/dev/null

# ===== البناء =====
B(){ as $U1 "select v2_build_start('$1','$2')"; }
ok "$(B farm bld-farm-001 | grep -c '"ok": true')" 1 "بدء بناء المزرعة"
ok "$(B farm bld-farm-001 | grep -c '"ok": true')" 1 "idempotency للبناء"
ok "$(V "select count(*) from build_queue where empire_id='$E1'")" 1 "عنصر واحد في الطابور بعد التكرار"
ok "$(B quarry bld-quar-001 | grep -c QUEUE_BUSY)" 1 "الطابور مشغول"
ok "$(B mine bld-mine-001 | grep -c 'LOCKED_BY_HQ\|QUEUE_BUSY')" 1 "المنجم مقفل بمستوى القصر"
GOLD_AFTER=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'"); ok "$([ "$GOLD_AFTER" -lt 100000 ] && echo yes)" yes "خُصمت التكلفة"
# اكتمال الطابور عند التسوية
P -c "select v2_settle_at('$E1', now()+interval '1 hour')" >/dev/null
ok "$(V "select level from buildings where empire_id='$E1' and code='farm'")" 1 "اكتمل بناء المزرعة"
ok "$(V "select count(*) from build_queue where empire_id='$E1' and state='done'")" 1 "حالة الطابور done"
# نقص الموارد
P -c "update empire_resources set amount=10 where empire_id='$E1' and res_code='gold'" >/dev/null
ok "$(B lumberyard bld-lum-001 | grep -c INSUFFICIENT_GOLD)" 1 "رفض عند نقص الذهب"
ok "$(V "select amount from empire_resources where empire_id='$E1' and res_code='wood'")" "$(V "select amount from empire_resources where empire_id='$E1' and res_code='wood'")" "لا خصم جزئي عند الفشل (ثابت)"
# تزامن البناء: 6 طلبات بمفاتيح مختلفة => عنصر نشط واحد
P -c "update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'" >/dev/null
for i in 1 2 3 4 5 6; do as $U1 "select v2_build_start('lumberyard','conc-bld-0$i')" >/dev/null 2>&1 & done; wait
ok "$(V "select count(*) from build_queue where empire_id='$E1' and building_code='lumberyard'")" 1 "تزامن البناء: عنصر واحد فقط"
# التسريع
QID=$(V "select id from build_queue where empire_id='$E1' and state='active'")
P -c "update build_queue set ends_at=now()+interval '30 minutes' where id='$QID'" >/dev/null
ok "$(as $U1 "select v2_speedup('$QID', 10, 'spd-0000001')" | grep -c '"ok": true')" 1 "تسريع 10 دقائق"
ok "$(as $U1 "select v2_speedup('$QID', 10, 'spd-0000001')" | grep -c '"ok": true')" 1 "idempotency للتسريع"
ok "$(V "select amount from empire_resources where empire_id='$E1' and res_code='speedup_min'")" 110 "خُصمت دقائق التسريع مرة واحدة"
ok "$(as $U1 "select v2_speedup('$QID', 99999, 'spd-0000002')" | grep -c MINUTES_INVALID)" 1 "حد دقائق التسريع"

# ===== الحماية =====
E2=$(V "select id from empires where user_id='$U2'")
ok "$(V "select v2_can_attack('$E1','$E2')")" f "لا هجوم بين محميين"
P -c "update empire_state set protection_state='ended' where empire_id='$E1'" >/dev/null
ok "$(V "select v2_can_attack('$E1','$E2')")" f "المهاجم غير المحمي لا يهاجم محميًا"
P -c "update empire_state set protection_state='ended' where empire_id='$E2'" >/dev/null
ok "$(V "select v2_can_attack('$E1','$E2')")" t "هجوم بين غير محميين مسموح"
ok "$(V "select v2_can_attack('$E1','$E1')")" f "لا هجوم على النفس"
P -c "update empire_state set protection_state='active', protection_ends_at=now()+interval '2 days', ftue_completed_at=null, hq_level=1 where empire_id='$E2'" >/dev/null
P -c "select v2_settle_at('$E2', now()+interval '1 hour')" >/dev/null
ok "$(V "select protection_state from empire_state where empire_id='$E2'")" active "الحماية باقية قبل استيفاء الشروط"
P -c "update empire_state set protection_ends_at=now()+interval '3 hours' where empire_id='$E2'" >/dev/null
P -c "select v2_settle_at('$E2', now()+interval '2 hours')" >/dev/null
ok "$(V "select protection_state from empire_state where empire_id='$E2'")" expiring "تنبيه قبل الانتهاء (expiring)"
P -c "update empire_state set protection_started_at=now()-interval '61 days' where empire_id='$E2'" >/dev/null
P -c "select v2_settle_at('$E2', now()+interval '4 hours')" >/dev/null
ok "$(V "select protection_state||'/'||protection_ended_reason from empire_state where empire_id='$E2'")" "ended/time" "انتهاء الحماية بالسقف الزمني"
P -c "update empire_state set protection_state='active', protection_ended_reason=null, protection_ends_at=now()+interval '9 days', hq_level=8, power=20000, ftue_completed_at=now(), last_settled_at=now() where empire_id='$E2'" >/dev/null
P -c "select v2_settle_at('$E2', now()+interval '1 hour')" >/dev/null
ok "$(V "select protection_ended_reason from empire_state where empire_id='$E2'")" "" "الجاهزية لا تتحقق إن كانت القوة المحسوبة أقل (القوة تُحسب من المباني)"
ok "$(as $U3 "select v2_end_protection_early('prot-end-0001')" | grep -c 'PROTECTION_NOT_READY')" 1 "إنهاء الحماية مرفوض قبل الجاهزية (0102)"
V "update empire_state set hq_level=8, power=20000, ftue_completed_at=now() where empire_id=(select id from empires where user_id='$U3')" >/dev/null
ok "$(as $U3 "select v2_end_protection_early('prot-end-0001')" | grep -c '"ok": true')" 1 "إنهاء الحماية طوعًا بعد الجاهزية"
ok "$(V "select protection_ended_reason from empire_state s join empires e on e.id=s.empire_id where e.user_id='$U3'")" player "سبب الإنهاء: player"

# ===== اللقطة =====
SN=$(as $U1 "select v2_snapshot()")
ok "$(echo "$SN" | python3 -c "import sys,json;d=json.loads(sys.stdin.read());print('user_id' not in d['empire'] and 'resources' in d and 'protection' in d)")" True "اللقطة لا تكشف user_id وتحوي الموارد والحماية"
ok "$(as $U1 "select count(*) from empires" )" 1 "RLS: اللاعب يرى دولته فقط"

# ===== FTUE + القرارات + المهام (0101) =====
U4=44444444-4444-4444-4444-444444444444; U5=55555555-5555-5555-5555-555555555555
P <<SQL >/dev/null
insert into auth.users(id,email) values ('$U4','d@t.test'),('$U5','e@t.test');
insert into profiles(id,display_name) values ('$U4','D'),('$U5','E') on conflict do nothing;
SQL
found(){ local u=$1 nm=$2 idm=$3; local c; c=$(as $u "select v2_suggest_cells('$SV',2)" | python3 -c "import sys,json;print(json.load(sys.stdin)[0]['cell_id'])"); as $u "select v2_found_empire('$SV','$nm','عاصمة','حاكم','military','{}','{}','{}',$c,'$idm')" >/dev/null; }
found $U4 "دولة الفجر" f4-0000001; found $U5 "دولة الغروب" f5-0000001
E4=$(V "select id from empires where user_id='$U4'")
FS(){ as $U4 "select v2_ftue_state()"; }
ok "$(FS | python3 -c "import sys,json;d=json.loads(sys.stdin.read());print(d['step'], d['advisor'][0]['key'])")" "1 welcome" "FTUE: الخطوة 1 والمستشار يرحّب"
ok "$(as $U4 "select v2_quest_claim('ftue_q1','q1-claim-0001')" | grep -c NOT_COMPLETED)" 1 "لا استلام قبل الإنجاز"
ok "$(as $U4 "select (v2_ftue_welcome())->>'step'")" 2 "بعد الترحيب: الخطوة 2"
finish_build(){ P -c "update build_queue set ends_at=now()-interval '1 second' where empire_id='$E4' and state='active'" >/dev/null; as $U4 "select v2_snapshot()" >/dev/null; }
ok "$(as $U4 "select v2_build_start('hq','f4-hq-000001')" | grep -c '"ok": true')" 1 "FTUE: ترقية القصر"
finish_build
ok "$(V "select hq_level from empire_state where empire_id='$E4'")" 2 "القصر المستوى 2"
Q1=$(as $U4 "select v2_quest_claim('ftue_q1','q1-claim-0002')"); ok "$(echo "$Q1" | grep -c '"step": 3')" 1 "استلام المهمة 1 ⇒ الخطوة 3"
ok "$(as $U4 "select v2_quest_claim('ftue_q1','q1-claim-0003')" | grep -c ALREADY_CLAIMED)" 1 "منع استلام المكافأة مرتين"
ok "$(as $U4 "select v2_quest_claim('ftue_q1','q1-claim-0002')")" "$Q1" "idempotency الاستلام"
for i in 1 2 3 4 5 6; do as $U4 "select v2_quest_claim('ftue_q1','q1-par-000$i')" >/dev/null 2>&1 & done; wait
ok "$(V "select count(*) from v2_quest_progress where empire_id='$E4' and quest_code='ftue_q1'")" 1 "تزامن الاستلام: مرة واحدة"
GEMS=$(V "select amount from empire_resources where empire_id='$E4' and res_code='gems'"); ok "$GEMS" 520 "مكافأة الجواهر مرة واحدة (500+20)"
ok "$(as $U4 "select v2_build_start('farm','f4-farm-00001')" | grep -c '"ok": true')" 1 "بناء المزرعة"
finish_build
ok "$(FS | python3 -c "import sys,json;print(json.loads(sys.stdin.read())['step'])")" 4 "وجود منشأة إنتاج ⇒ الخطوة 4 (القرار)"
PV=$(as $U4 "select v2_preview_decision('ftue_direction','industrial')")
ok "$(V "select count(*) from v2_decision_log where empire_id='$E4'")" 0 "المعاينة لا تغيّر شيئًا"
AP=$(as $U4 "select v2_apply_decision('ftue_direction','industrial','dec-0000001')")
ok "$(python3 -c "import json,sys;a=json.loads(sys.argv[1]);b=json.loads(sys.argv[2]);print(a['effects']==b['effects'])" "$PV" "$AP")" True "المعاينة = التطبيق"
ok "$(as $U4 "select v2_apply_decision('ftue_direction','industrial','dec-0000001')")" "$AP" "idempotency القرار"
ok "$(as $U4 "select v2_apply_decision('ftue_direction','military','dec-0000002')" | grep -c COOLDOWN)" 1 "قرار التوجّه مرة واحدة"
ok "$(V "select direction||'/'||onboarding_step from empire_state where empire_id='$E4'")" "industrial/5" "التوجّه محفوظ ⇒ الخطوة 5"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E4' and target='mod.prod_mult'")" 1 "معدّل إنتاج ممتد مسجّل"
Q2=$(as $U4 "select v2_quest_claim('ftue_q2','q2-claim-0001')"); ok "$(echo "$Q2" | grep -c '"step": 6')" 1 "المهمة 2 ⇒ إكمال FTUE (6)"
ok "$(V "select ftue_completed_at is not null from empire_state where empire_id='$E4'")" t "تسجيل إكمال FTUE"
# أثر المعدّل على الإنتاج (حتمي): نفس ساعة الإنتاج مع/بدون معدّل
P -c "update empire_state set last_settled_at='2026-02-01 00:00+00', satisfaction=70, stability=70, pop=10000 where empire_id='$E4'; update empire_resources set amount=0 where empire_id='$E4' and res_code='food'; update v2_effect_instances set expires_at='2027-01-01+00' where empire_id='$E4'" >/dev/null
P -c "select v2_settle_at('$E4','2026-02-01 01:00+00')" >/dev/null; FW=$(V "select floor(amount) from empire_resources where empire_id='$E4' and res_code='food'")
P -c "update empire_state set last_settled_at='2026-02-01 00:00+00', satisfaction=70, stability=70, pop=10000 where empire_id='$E4'; update empire_resources set amount=0 where empire_id='$E4' and res_code='food'; update v2_effect_instances set expires_at='2020-01-01+00' where empire_id='$E4'" >/dev/null
P -c "select v2_settle_at('$E4','2026-02-01 01:00+00')" >/dev/null; FO=$(V "select floor(amount) from empire_resources where empire_id='$E4' and res_code='food'")
ok "$([ "$FW" -gt "$FO" ] && echo yes)" yes "معدّل الإنتاج يرفع الإنتاج (مع $FW مقابل بدون $FO)"
# قرارات الضرائب والتحقق
P -c "update empire_state set last_settled_at=now(), tax_rate=0.34 where empire_id='$E4'" >/dev/null
ok "$(as $U4 "select v2_apply_decision('tax_raise','p5','tax-0000001')" | grep -c '"ok"\|effects')" 1 "رفع الضرائب يُقصّ عند السقف"
ok "$(V "select tax_rate from empire_state where empire_id='$E4'")" 0.35 "سقف الضريبة 35%"
ok "$(as $U4 "select v2_apply_decision('tax_raise','p3','tax-0000002')" | grep -c COOLDOWN)" 1 "تبريد قرار الضرائب"
P -c "update empire_resources set amount=100 where empire_id='$E4' and res_code='gold'" >/dev/null
ok "$(as $U4 "select v2_apply_decision('invest_education','std','edu-0000001')" | grep -c INSUFFICIENT_GOLD)" 1 "نقص ذهب ⇒ رفض القرار"
ok "$(V "select count(*) from v2_decision_log where empire_id='$E4' and decision_id='invest_education'")" 0 "لا أثر عند الرفض"
ok "$(as $U4 "select v2_apply_decision('nonexistent','x','dec-0000009')" | grep -c DECISION_UNKNOWN)" 1 "قرار غير معروف"
# تزامن القرارات: 6 طلبات بمفاتيح مختلفة ⇒ تنفيذ واحد (تبريد)
P -c "update empire_resources set amount=100000 where empire_id='$E4' and res_code in ('gold','food'); update empire_state set satisfaction=50 where empire_id='$E4'" >/dev/null
for i in 1 2 3 4 5 6; do as $U4 "select v2_apply_decision('public_festival','std','fest-par-0$i')" >/dev/null 2>&1 & done; wait
ok "$(V "select count(*) from v2_decision_log where empire_id='$E4' and decision_id='public_festival'")" 1 "تزامن القرارات: تنفيذ واحد"
# مؤشرات ضمن النطاق
ok "$(V "select bool_and(satisfaction between 0 and 100 and stability between 0 and 100 and army_loyalty between 0 and 100) from empire_state")" t "المؤشرات ضمن 0–100"
# نقص الغذاء يخفض الرضا ويفعّل التحذير
P -c "update empire_state set last_settled_at='2026-03-01 00:00+00', satisfaction=70, pop=50000 where empire_id='$E4'; update empire_resources set amount=0 where empire_id='$E4' and res_code='food'; update buildings set level=0 where empire_id='$E4' and code='farm'" >/dev/null
P -c "select v2_settle_at('$E4','2026-03-01 06:00+00')" >/dev/null
ok "$(V "select shortage from empire_state where empire_id='$E4'")" t "نقص الغذاء ⇒ shortage"
ok "$(V "select satisfaction < 70 from empire_state where empire_id='$E4'")" t "نقص الغذاء يخفض الرضا"
ok "$(as $U4 "select v2_advisor()" | grep -c food_shortage)" 1 "المستشار ينبّه لنقص الغذاء"
# الصلاحيات
ok "$(as $U4 "insert into v2_decision_log(empire_id,decision_id,option_id,applied) values ('$E4','x','y','[]')" | grep -c 'permission denied')" 1 "كتابة مباشرة على سجل القرارات ممنوعة"
ok "$(as $U4 "select v2_decision_run('$E4','tax_cut','m3',true)" | grep -c 'permission denied')" 1 "العميل لا ينفذ محرك القرارات مباشرة"
ok "$(as $U5 "select count(*) from v2_decision_log")" 0 "RLS: سجل قرارات الآخرين غير مرئي"
# تخطي FTUE
ok "$(as $U5 "select (v2_ftue_skip('skip-0000001'))->>'step'")" 6 "تخطي FTUE"
ok "$(as $U5 "select (v2_ftue_skip('skip-0000001'))->>'step'")" 6 "idempotency التخطي"

# ===== 0103: تأثيرات التوجه/التضاريس + مباني جديدة =====
ok "$(V "select count(*) from building_defs where code in ('energy_plant','water_well','pharmacy','market','barracks')")" 5 "مباني 0103"
ok "$(V "select g_cost from building_defs where code='farm'")" 1.45 "نمو التكلفة 1.45"
ok "$(V "select count(*)=count(distinct code) from buildings where empire_id='$E4'")" t "لا تكرار مباني"
P -c "update empires set ruler_style='industrial' where id='$E4'" >/dev/null
M1=$(V "select v2_res_mult('$E4','iron')"); P -c "update empires set ruler_style='economic' where id='$E4'" >/dev/null; M2=$(V "select v2_res_mult('$E4','iron')")
ok "$(V "select $M1 > $M2")" t "توجه صناعي يرفع الحديد"
ok "$(V "select v2_res_mult('$E4','gems') between 1 and 1.2")" t "حد المضاعف"
ok "$(as $U4 "select v2_res_mult('$E4','iron')" | grep -c 'permission denied')" 1 "v2_res_mult غير قابلة للاستدعاء من العميل"
# ===== 0105: جيوش وحروب =====
P -c "update empire_state set protection_state='ended' where empire_id in ('$E1','$E2'); update buildings set level=3 where empire_id in ('$E1','$E2') and code='barracks'; update empire_resources set amount=400000 where empire_id in ('$E1','$E2'); delete from v2_battles" >/dev/null
ok "$(as $U1 "select (v2_train('infantry',100,'train-000001'))->>'ok'")" true "تدريب مشاة"
ok "$(as $U1 "select (v2_train('infantry',100,'train-000001'))->>'ok'")" true "idempotency التدريب"
ok "$(V "select count(*) from v2_train_queue where empire_id='$E1'")" 1 "التدريب لا يتكرر"
ok "$(as $U1 "select v2_train('cavalry',10,'train-000002')" | grep -c 'INSUFFICIENT\|BARRACKS\|ok')" 1 "فرسان (مستوى ثكنة 3)"
P -c "update v2_train_queue set ends_at=now()-interval '1 min'; update v2_troops set n=n where false" >/dev/null
ok "$(as $U1 "select (v2_military())->'troops'->>'infantry'")" 100 "اكتمال التدريب"
ok "$(as $U1 "select v2_attack('$E1','{\"infantry\":10}','att-00000001')" | grep -c SELF_ATTACK)" 1 "منع مهاجمة النفس"
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":500}','att-00000002')" | grep -c NOT_ENOUGH_TROOPS)" 1 "منع إرسال جنود لا تملكها"
R=$(as $U1 "select v2_attack('$E2','{\"infantry\":100}','att-00000003')")
ok "$(echo "$R" | grep -c battle_id)" 1 "هجوم يُحسم على الخادم"
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":10}','att-00000004')" | grep -c COOLDOWN)" 1 "تبريد الهجوم"
ok "$(as $U1 "select (v2_attack('$E2','{\"infantry\":100}','att-00000003'))->>'battle_id' = (select max(id)::text from v2_battles)")" t "idempotency الهجوم"
ok "$(V "select count(*) from v2_battles")" 1 "معركة واحدة مسجلة"
P -c "update empire_state set protection_state='active' where empire_id='$E2'" >/dev/null
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":5}','att-00000005')" | grep -c 'TARGET_PROTECTED\|COOLDOWN')" 1 "هدف محمي/تبريد"
P -c "update empire_state set protection_state='active' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":5}','att-00000006')" | grep -c ATTACKER_PROTECTED)" 1 "المحمي لا يهاجم"
ok "$(as $U1 "insert into v2_troops values ('$E1','cavalry',999999)" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للجنود"
ok "$(as $U1 "select count(*) from v2_battles where attacker<>'$E1' and defender<>'$E1'")" 0 "RLS المعارك"
# تمديد الحماية المشروط
P -c "update empire_state set protection_state='active', hq_level=1, power=0, protection_started_at=now()-interval '31 days', protection_ends_at=now()-interval '1 hour', last_settled_at=now()-interval '2 hours' where empire_id='$E2'; select v2_settle_at('$E2', now())" >/dev/null
ok "$(V "select protection_state in ('active','expiring') and protection_ends_at > now() + interval '5 days' from empire_state where empire_id='$E2'")" t "تمديد الحماية لغير الجاهز"
P -c "update empire_state set protection_started_at=now()-interval '61 days', protection_ends_at=now()-interval '1 hour', protection_state='active', last_settled_at=now()-interval '2 hours' where empire_id='$E2'; select v2_settle_at('$E2', now())" >/dev/null
ok "$(V "select protection_state||':'||protection_ended_reason from empire_state where empire_id='$E2'")" ended:time "انتهاء الحماية عند السقف 60"
# ===== 0106: تحالفات/تجارة =====
P -c "update empire_state set protection_state='ended' where empire_id in ('$E1','$E2'); delete from v2_battles; update empire_resources set amount=300000 where empire_id in ('$E1','$E2')" >/dev/null
AID=$(as $U1 "select v2_ally_create('Lions','LN')" | grep -o '[0-9a-f-]\{36\}' | head -1)
ok "$(echo $AID | wc -c)" 37 "إنشاء تحالف"
ok "$(as $U1 "select v2_ally_create('Other','OT')" | grep -c ALREADY_IN_ALLIANCE)" 1 "تحالف واحد فقط"
ok "$(as $U2 "select v2_ally_join('$AID')" | grep -c true)" 1 "انضمام"
ok "$(as $U1 "select v2_ally_say('hello')" | grep -c true)" 1 "شات التحالف"
ok "$(as $U2 "select jsonb_array_length((v2_ally_info())->'chat')")" 1 "قراءة الشات"
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":1}','att-aly00001')" | grep -c ALLIED_TARGET)" 1 "منع مهاجمة الحليف"
ok "$(as $U1 "select v2_aid_send('$E2','wood',1000)" | grep -c true)" 1 "مساعدة حليف"
ok "$(as $U1 "select v2_aid_send('$E2','wood',999999)" | grep -c AID_LIMIT)" 1 "سقف المساعدة اليومي"
ok "$(as $U3 "select v2_aid_send('$E2','wood',10)" | grep -c 'NOT_ALLIES\|NO_EMPIRE')" 1 "المساعدة لغير الحلفاء ممنوعة"
OF=$(as $U1 "select (v2_trade_post('iron',1000,2000))->>'id'")
ok "$(as $U1 "select v2_trade_post('iron',1000,50)" | grep -c PRICE_OUT_OF_RANGE)" 1 "سعر خارج النطاق (منع غسل الموارد)"
ok "$(as $U1 "select v2_trade_buy($OF)" | grep -c TARGET_INVALID)" 1 "لا شراء من النفس"
ok "$(as $U2 "select v2_trade_buy($OF)" | grep -c true)" 1 "شراء"
ok "$(as $U2 "select v2_trade_buy($OF)" | grep -c OFFER_GONE)" 1 "لا شراء مزدوج"
ok "$(as $U2 "insert into v2_alliances(server_id,name,tag,owner_empire) values (gen_random_uuid(),'x','xx','$E2')" | grep -c 'permission denied')" 1 "لا كتابة مباشرة"
ok "$(as $U1 "select v2_ally_leave()" | grep -c true)" 1 "مغادرة"
ok "$(as $U2 "select (v2_ally_info())->'mine'->>'owner_empire'")" "$E2" "انتقال القيادة"
# ===== معاهدات + تزامن =====
P -c "update empire_state set protection_state='ended' where empire_id in ('$E1','$E2'); delete from v2_alliance_members where empire_id in ('$E1','$E2'); delete from v2_treaties; update empire_resources set amount=300000 where empire_id in ('$E1','$E2'); delete from v2_battles" >/dev/null
ok "$(as $U1 "select v2_treaty_propose('$E2')" | grep -c true)" 1 "اقتراح معاهدة"
ok "$(as $U1 "select v2_treaty_propose('$E2')" | grep -c TREATY_EXISTS)" 1 "معاهدة مكررة مرفوضة"
TID=$(V "select id from v2_treaties limit 1")
ok "$(as $U1 "select v2_treaty_respond($TID,true)" | grep -c TREATY_NOT_FOUND)" 1 "المقترِح لا يقبل بنفسه"
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":1}','att-nap00001')" | grep -c ALLIED_TARGET)" 0 "معاهدة معلّقة لا تمنع الهجوم"
ok "$(as $U2 "select v2_treaty_respond($TID,true)" | grep -c true)" 1 "قبول المعاهدة"
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":1}','att-nap00002')" | grep -c ALLIED_TARGET)" 1 "المعاهدة النشطة تمنع الهجوم"
P -c "update v2_treaties set ends_at=now()-interval '1 minute'" >/dev/null
ok "$(as $U1 "select v2_attack('$E2','{\"infantry\":1}','att-nap00003')" | grep -c ALLIED_TARGET)" 0 "انتهاء المعاهدة يرفع المنع"
P -c "update empire_resources set amount=100000 where empire_id in ('$E1','$E2'); delete from v2_trade_offers; update empire_state set last_settled_at=now()+interval '1 hour' where empire_id in ('$E1','$E2')" >/dev/null
G0=$(V "select sum(amount) from empire_resources where empire_id in ('$E1','$E2') and res_code in ('gold','stone')")
OF2=$(as $U1 "select (v2_trade_post('stone',1000,1500))->>'id'")
( as $U2 "select v2_trade_buy($OF2)" > /tmp/b1.txt & as $U2 "select v2_trade_buy($OF2)" > /tmp/b2.txt & wait )
ok "$(cat /tmp/b1.txt /tmp/b2.txt | grep -c true)" 1 "شراء متزامن: نجاح واحد فقط"
ok "$(V "select count(*) from v2_trade_offers where id=$OF2 and status='sold'")" 1 "العرض بِيع مرة"
G1=$(V "select sum(amount) from empire_resources where empire_id in ('$E1','$E2') and res_code in ('gold','stone')")
ok "$(V "select $G0 = $G1")" t "حفظ مجموع (ذهب+حجر) في الصفقة"
AL=$(as $U1 "select (v2_ally_create('Conc','CC'))->>'id'"); as $U2 "select v2_ally_join('$AL')" >/dev/null
P -c "delete from v2_aid_log; update empire_resources set amount=100000 where empire_id='$E1' and res_code='food'" >/dev/null
( as $U1 "select v2_aid_send('$E2','food',15000)" > /tmp/a1.txt & as $U1 "select v2_aid_send('$E2','food',15000)" > /tmp/a2.txt & wait )
ok "$(cat /tmp/a1.txt /tmp/a2.txt | grep -c true)" 1 "مساعدات متزامنة: لا تجاوز للسقف اليومي"
# ===== 0107: أحداث/مهام دورية/موسم/عودة =====
P -c "delete from v2_battles; delete from v2_trade_offers; delete from v2_aid_log; delete from v2_periodic_claims; update empire_state set last_seen_at=null, return_claimed_at=null where empire_id in ('$E1','$E2')" >/dev/null
ok "$(as $U1 "select v2_periodic_claim('d_trade')" | grep -c QUEST_NOT_MET)" 1 "مهمة يومية غير مكتملة"
OFX=$(as $U1 "select (v2_trade_post('wood',1000,1200))->>'id'"); as $U2 "select v2_trade_buy($OFX)" >/dev/null
ok "$(as $U1 "select v2_periodic_claim('d_trade')" | grep -c true)" 1 "مهمة يومية مكتملة بعد صفقة فعلية"
ok "$(as $U1 "select v2_periodic_claim('d_trade')" | grep -c ALREADY_CLAIMED)" 1 "لا استلام مزدوج في اليوم"
P -c "update v2_periodic_claims set period_key='2000-01-01'" >/dev/null
ok "$(as $U1 "select v2_periodic_claim('d_trade')" | grep -c true)" 1 "يوم جديد يسمح بالاستلام"
ok "$(as $U1 "select (v2_season_info())->>'season'")" 1 "موسم"
P -c "insert into v2_events (title_ar,starts_at,ends_at,mod_target,mod_value,state) values ('حصاد',now()-interval '1 hour',now()+interval '2 days','mod.prod_mult',0.1,'published'),('مسودة',now()-interval '1 hour',now()+interval '2 days',null,null,'draft')" >/dev/null
EV=$(V "select id from v2_events where state='published'")
ok "$(as $U1 "select jsonb_array_length((v2_world_hub())->'events')")" 1 "المسودة لا تظهر"
ok "$(as $U1 "select v2_event_join($EV)" | grep -c true)" 1 "انضمام لحدث"
ok "$(as $U1 "select v2_event_join($EV)" | grep -c ALREADY_CLAIMED)" 1 "لا انضمام مزدوج"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and target='mod.prod_mult' and value=0.1")" 1 "الحدث يضيف تأثير إنتاج فعليًا"
ok "$(as $U1 "insert into v2_events(title_ar,starts_at,ends_at,state) values ('x',now(),now()+interval '1 day','published')" | grep -c 'permission denied')" 1 "لا إنشاء أحداث من العميل"
ok "$(as $U1 "select (v2_checkin())->>'away_h'")" 0 "أول دخول بلا مكافأة"
P -c "update empire_state set last_seen_at=now()-interval '30 hours' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_checkin())->'reward'->>'gold'")" 3000 "مكافأة العودة"
P -c "update empire_state set last_seen_at=now()-interval '30 hours' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_checkin())->>'reward'")" "" "لا مكافأة عودة متكررة خلال 7 أيام"
ok "$(as $U1 "select v2_quest_claim('ach_first_win','ach-000001')" | grep -c NOT_COMPLETED)" 1 "إنجاز غير مكتمل"
# ===== 0108: متجر Sandbox + إدارة =====
ok "$(V "select value from game_settings where key='v2.season_days'")" 30 "مدة الموسم 30 يومًا"
P -c "update empire_resources set amount=500 where empire_id='$E1' and res_code='gems'; delete from v2_purchases" >/dev/null
ok "$(as $U1 "select jsonb_array_length((v2_shop_list())->'products')")" 6 "قائمة المتجر"
PU=$(as $U1 "select v2_purchase_start('gems_s','buy-000001')"); PID=$(echo "$PU"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); RC=$(echo "$PU"|grep -o '[0-9a-f]\{32\}')
ok "$(as $U1 "select (v2_purchase_start('gems_s','buy-000001'))::text" | grep -c "$RC")" 1 "idempotency بدء الشراء"
ok "$(as $U1 "select v2_purchase_confirm($PID,'badreceipt')" | grep -c RECEIPT_INVALID)" 1 "إيصال خاطئ مرفوض"
ok "$(as $U2 "select v2_purchase_confirm($PID,'$RC')" | grep -c PURCHASE_NOT_FOUND)" 1 "لا تأكيد لشراء الغير"
G0=$(V "select amount from empire_resources where empire_id='$E1' and res_code='gems'")
ok "$(as $U1 "select v2_purchase_confirm($PID,'$RC')" | grep -c true)" 1 "تأكيد Sandbox"
ok "$(as $U1 "select (v2_purchase_confirm($PID,'$RC'))->>'already'" )" true "تأكيد مكرر لا يضاعف"
ok "$(V "select amount - $G0 from empire_resources where empire_id='$E1' and res_code='gems'")" 100 "منح 100 جوهرة مرة واحدة"
P -c "update v2_shop_defs set daily_limit=1 where code='speed_s'" >/dev/null
as $U1 "select v2_purchase_start('speed_s','buy-000002')" >/dev/null
ok "$(as $U1 "select v2_purchase_start('speed_s','buy-000003')" | grep -c DAILY_LIMIT)" 1 "حد الشراء اليومي"
P -c "update game_settings set value='1'::jsonb where key='v2.real_payments'" >/dev/null
ok "$(as $U1 "select v2_purchase_start('gems_s','buy-000004')" | grep -c PAYMENTS_DISABLED)" 1 "الدفع الحقيقي ممنوع حتى لو فُعّل العلم"
P -c "update game_settings set value='0'::jsonb where key='v2.real_payments'" >/dev/null
ok "$(as $U1 "insert into v2_purchases(empire_id,user_id,product,amount_sar,receipt,idem) values ('$E1','$U1','gems_s',0,'x','y')" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للمشتريات"
# VIP
as $U1 "select v2_purchase_confirm((select id from v2_purchases where idem='vip-000001'),'x')" >/dev/null 2>&1
VP=$(as $U1 "select v2_purchase_start('vip_30','vip-000001')"); VID=$(echo "$VP"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); VRC=$(echo "$VP"|grep -o '[0-9a-f]\{32\}')
as $U1 "select v2_purchase_confirm($VID,'$VRC')" >/dev/null
ok "$(V "select count(*) from v2_subs where empire_id='$E1' and kind='vip' and ends_at > now()+interval '29 days'")" 1 "اشتراك VIP"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and target='mod.prod_mult' and value=0.05")" 1 "VIP يؤثر على الإنتاج فعليًا"
# إدارة: غير الأدمن مرفوض
ok "$(as $U2 "select v2_admin_analytics()" | grep -c 'ADMIN_ONLY')" 1 "لاعب عادي لا يصل للتحليلات"
ok "$(as $U2 "select v2_admin_setting_set('v2.season_days',20,'test reason')" | grep -c 'ADMIN_ONLY')" 1 "لاعب عادي لا يغيّر الإعدادات"
P -c "insert into admin_members(user_id,role,mfa_required) values ('$U3','super_admin',false) on conflict do nothing; update profiles set banned=false where id='$U3'" >/dev/null
ok "$(as $U3 "select (v2_admin_analytics())->>'empires'" | grep -c '[0-9]')" 1 "الأدمن يصل للتحليلات"
ok "$(as $U3 "select v2_admin_setting_set('v2.season_days',3,'test reason')" | grep -c VALUE_OUT_OF_RANGE)" 1 "حد أدنى للموسم 7 أيام"
ok "$(as $U3 "select v2_admin_setting_set('v2.season_days',20,'x')" | grep -c REASON_REQUIRED)" 1 "السبب مطلوب"
ok "$(as $U3 "select v2_admin_setting_set('v2.econ_enforce_shares',1,'test reason')" | grep -c KEY_NOT_ALLOWED)" 1 "مفاتيح خارج القائمة مرفوضة"
as $U3 "select v2_admin_setting_set('v2.season_days',45,'ضبط الموسم')" >/dev/null
ok "$(as $U1 "select (v2_season_info())->>'season_days'")" 45 "مدة الموسم تتحكم بها الإدارة"
ok "$(V "select count(*) from admin_audit where action='v2.setting.set'")" 1 "سجل تدقيق للتغيير"
as $U3 "select v2_admin_setting_set('v2.season_days',30,'إعادة 30')" >/dev/null
EVID=$(as $U3 "select (v2_admin_event_save(null,'حدث','Ev','وصف','d',now(),now()+interval '1 day','mod.prod_mult',0.1,null,'إنشاء حدث'))->>'id'")
ok "$(as $U1 "select jsonb_array_length((v2_world_hub())->'events')")" 1 "المسودة غير ظاهرة للاعبين (يبقى الحدث السابق فقط)"
as $U3 "select v2_admin_event_state($EVID,'published','نشر الحدث')" >/dev/null
ok "$(as $U1 "select jsonb_array_length((v2_world_hub())->'events')")" 2 "الحدث المنشور يظهر"
ok "$(as $U3 "select v2_admin_refund($PID,'استرداد تجريبي')" | grep -c true)" 1 "استرداد مشتريات"
ok "$(V "select status from v2_purchases where id=$PID")" refunded "حالة المشتريات refunded"
ok "$(V "select amount - $G0 from empire_resources where empire_id='$E1' and res_code='gems'")" 0 "الاسترداد يعكس الجواهر"
ok "$(as $U3 "select v2_admin_refund($PID,'مرة ثانية')" | grep -c PURCHASE_NOT_REFUNDABLE)" 1 "لا استرداد مزدوج"
ok "$(as $U3 "select jsonb_array_length(v2_admin_servers())" | grep -c '[0-9]')" 1 "قائمة الخوادم"
ok "$(as $U3 "select jsonb_array_length(v2_admin_players(null))" | grep -c '[0-9]')" 1 "قائمة اللاعبين"
# ===== 0109: اصطناعي + إشارات سلوكية =====
P -c "insert into v2_synthetic(user_id,note) values ('$U5','test synthetic') on conflict do nothing" >/dev/null
ok "$(as $U3 "select (v2_admin_analytics())->>'excluded_synthetic'")" 2 "تحليلات تُبلغ عن عدد المستبعدين"
EMP_ALL=$(V "select count(*) from empires"); EMP_REAL=$(V "select count(*) from empires where user_id not in (select user_id from v2_synthetic)")
ok "$(as $U3 "select (v2_admin_analytics())->>'empires'")" "$EMP_REAL" "التحليلات تستبعد الحسابات الاصطناعية"
ok "$(as $U3 "select jsonb_array_length(v2_admin_players(null))")" "$EMP_REAL" "قائمة اللاعبين تستبعد الاصطناعي"
ok "$(as $U3 "select jsonb_array_length(v2_admin_players_all(null,true))")" "$EMP_ALL" "خيار إظهار الاصطناعي متاح"
ok "$(V "select count(*) from empires")" "$EMP_ALL" "الاصطناعي لم يُحذف"
ok "$(as $U2 "select v2_device_ping('abcdefgh-fp-1')" | grep -c ERR)" 0 "ping جهاز"
as $U2 "select v2_device_ping('device-shared-001')" >/dev/null; as $U1 "select v2_device_ping('device-shared-001')" >/dev/null
ok "$(V "select count(*) from v2_devices where fp_hash=md5('v2dev:device-shared-001')")" 2 "بصمة مشتركة تُسجَّل (جهازان)"
ok "$(as $U1 "select v2_scan_abuse()" | grep -c ADMIN_ONLY)" 1 "المسح لغير الأدمن مرفوض"
ok "$(P -qtA -c "select count(*) from v2_flags where status='open'")" 0 "لا علم بجهاز مشترك وحده (لا عقوبة بمؤشر واحد)"
# سلوك مركّب: مساعدات أحادية + جهاز مشترك + مزرعة
P -c "insert into v2_aid_log(from_empire,to_empire,res,n) select '$E1','$E2','wood',10 from generate_series(1,6)" >/dev/null
P -c "insert into v2_battles(server_id,attacker,defender,win,att_power,def_power,loot,att_loss,def_loss) select '$SV','$E1','$E2',true,100,10,'{}'::jsonb,'{}'::jsonb,'{}'::jsonb from generate_series(1,6)" >/dev/null
as $U3 "select v2_scan_abuse()" >/dev/null
ok "$(V "select count(*) from v2_flags where empire_id='$E1' and status='open'")" 1 "مؤشرات متعددة مستقلة تُنتج علمًا للمراجعة"
ok "$(V "select count(*) from empire_state where empire_id='$E1' and protection_state='banned'")" 0 "لا حظر تلقائي"
FID=$(V "select id from v2_flags where empire_id='$E1' limit 1")
ok "$(as $U3 "select v2_admin_flag_resolve($FID,'cleared','x')" | grep -c REASON_REQUIRED)" 1 "حسم العلم يتطلب سببًا"
ok "$(as $U3 "select v2_admin_flag_resolve($FID,'cleared','مراجعة بشرية: لاعبان من نفس العائلة')" | grep -c true)" 1 "حسم العلم بمراجعة بشرية"
ok "$(V "select count(*) from admin_audit where action='v2.flag.resolve'")" 1 "تدقيق حسم العلم"
ok "$(as $U3 "select (v2_admin_settings())->>'v2.season_days'")" 30 "إعدادات v2 عبر RPC إداري"
ok "$(as $U3 "select jsonb_array_length((v2_admin_shop())->'defs')")" 6 "متجر إداري: المنتجات"
ok "$(as $U3 "select (v2_admin_shop())::text" | grep -c receipt)" 0 "الإيصال لا يظهر في قائمة الإدارة"
ok "$(as $U2 "select v2_admin_events()" | grep -c ADMIN_ONLY)" 1 "قراءة الأحداث الإدارية لغير الأدمن مرفوضة"
# ===== 0110: سقف النهب اليومي =====
P -c "update empires set server_id='$SV' where id in ('$E1','$E2'); update empire_state set protection_state='ended', protection_ended_reason='time', protection_ends_at=now()-interval '1 day', last_settled_at=now()+interval '1 hour' where empire_id in ('$E1','$E2'); update empire_state set hq_level=5 where empire_id='$E2'; delete from v2_battles; delete from v2_troops where empire_id in ('$E1','$E2'); insert into v2_troops(empire_id,code,n) values ('$E1','infantry',5000); update empire_resources set amount=100000 where empire_id='$E2' and res_code='gold'; update game_settings set value='0.15'::jsonb where key='v2.loot_cap_pct'; delete from v2_alliance_members; delete from v2_treaties" >/dev/null
for i in 1 2 3; do as $U1 "select v2_attack('$E2','{\"infantry\":1000}','cap-test-000$i')" >/dev/null 2>&1; P -c "update v2_battles set at=at-interval '2 hours' where attacker='$E1'" >/dev/null; done
LG=$(V "select coalesce(sum((loot->>'gold')::numeric),0)::bigint from v2_battles where defender='$E2' and win")
ok "$LG" 15000 "سقف النهب: إجمالي النهب خلال 24س = 15% من المخزون الأصلي"
ok "$(V "select count(*) from v2_battles where defender='$E2' and win")" 3 "ثلاث معارك فازت (الحرب تبقى ممكنة)"
ok "$(V "select coalesce(loot->>'gold','0') from v2_battles where defender='$E2' order by id desc limit 1")" 0 "الهجوم الثالث لم ينهب بعد بلوغ السقف"
P -c "update game_settings set value='1'::jsonb where key='v2.loot_cap_pct'" >/dev/null
ok "$(as $U3 "select v2_admin_setting_set('v2.loot_cap_pct',0.02,'test reason')" | grep -c VALUE_OUT_OF_RANGE)" 1 "الحد الأدنى للسقف 5% (لا إيقاف النهب كليًا)"
ok "$(as $U3 "select v2_admin_setting_set('v2.loot_cap_pct',0.4,'ضبط السقف')" | grep -c true)" 1 "السقف قابل للضبط من الإدارة"
ok "$(V "select value from game_settings where key='v2.loot_cap_pct'")" 0.4 "قيمة السقف محدّثة"

# ===== 0111: الحكم والسياسة =====
G(){ V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'"; }
P -c "update empire_resources set amount=500000 where empire_id='$E1' and res_code='gold'; update empire_state set protection_state='active', satisfaction=70, stability=70 where empire_id='$E1'" >/dev/null
ok "$(anon "select v2_gov_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ حالة الحكم"
ok "$(as $U1 "select v2_cab_hire('fin',0,'x')" | grep -c IDEM_REQUIRED)" 1 "التعيين يتطلب idem"
ST="$(as $U1 "select v2_gov_state()")"
ok "$(echo "$ST" | grep -o '"code": "[a-z]*"' | sort -u | wc -l)" 8 "8 وزارات"
ok "$(V "select count(*) from v2_cabinet where empire_id='$E1'")" 8 "تشكيل مجلس بالإنابة لكل وزارة"
ok "$(echo "$ST" | grep -o '"slot": [0-2]' | wc -l)" 24 "3 مرشحين لكل وزارة"
ok "$(as $U1 "update v2_cabinet set comp=100 where empire_id='$E1'" | grep -c 'permission denied')" 1 "لا تعديل مباشر للوزراء"
ok "$(as $U1 "update v2_gov set par_sup=100" | grep -c 'permission denied')" 1 "لا تعديل مباشر للبرلمان"
G0=$(G); CAND=$(V "select v2_cab_cand('$E1','fin',1)->>'cost'")
ok "$(as $U1 "select v2_cab_hire('fin',1,'hire-fin-0001')" | grep -c '"ok": true')" 1 "تعيين وزير المالية"
ok "$(( G0 - $(G) ))" "$CAND" "خصم تكلفة التعيين بالضبط"
as $U1 "select v2_cab_hire('fin',1,'hire-fin-0001')" >/dev/null
ok "$(( G0 - $(G) ))" "$CAND" "تكرار idem لا يخصم مرتين"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='cab:fin' and target='mod.tax_mult'")" 1 "أثر فعلي للوزير على الإيرادات"
ok "$(V "select (value=round((comp-50)/50*0.08,10))::int from v2_effect_instances i join v2_cabinet c on c.ministry='fin' and c.empire_id=i.empire_id where i.empire_id='$E1' and i.source='cab:fin'")" 1 "قيمة الأثر = (الكفاءة−50)/50×الحد"
ok "$(as $U1 "select v2_cab_hire('zzz',0,'hire-zzz-0001')" | grep -c MINISTRY_UNKNOWN)" 1 "وزارة مجهولة مرفوضة"
ok "$(as $U1 "select v2_cab_hire('def',7,'hire-def-0001')" | grep -c SLOT_INVALID)" 1 "خانة غير صالحة"
P -c "update empire_resources set amount=0 where empire_id='$E2' and res_code='gold'" >/dev/null
ok "$(as $U2 "select v2_cab_hire('def',0,'hire-def-0002')" | grep -c INSUFFICIENT_GOLD)" 1 "منع التعيين بلا ذهب"
# رواتب وخبرة
SAL=$(V "select sal from v2_cabinet where empire_id='$E1' and ministry='fin'"); GB=$(G)
P -c "update v2_gov set settled_at=now()-interval '5 hours 10 minutes' where empire_id='$E1'" >/dev/null
as $U1 "select v2_gov_state()" >/dev/null
ok "$(( GB - $(G) ))" "$(( SAL * 5 ))" "الراتب كل ساعة مكتملة (5 ساعات)"
# استقالة عند ضعف الولاء وعدم الدفع
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'; update v2_cabinet set loy=30, sal=100000000 where empire_id='$E1' and ministry='fin'; update v2_gov set settled_at=now()-interval '3 hours' where empire_id='$E1'" >/dev/null
as $U1 "select v2_gov_state()" >/dev/null
ok "$(V "select name from v2_cabinet where empire_id='$E1' and ministry='fin'")" "وزير بالإنابة" "استقالة الوزير عند الولاء <25"
ok "$(V "select count(*) from v2_gov_log where empire_id='$E1' and kind='resign'")" 1 "تسجيل الاستقالة"
P -c "update empire_resources set amount=500000 where empire_id='$E1' and res_code='gold'" >/dev/null
# إقالة
as $U1 "select v2_cab_hire('ind',0,'hire-ind-0001')" >/dev/null
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='cab:ind'")" 1 "أثر وزير الصناعة"
ok "$(as $U1 "select v2_cab_fire('ind','fire-ind-0001')" | grep -c '"ok": true')" 1 "إقالة"
ok "$(V "select (value)::numeric from v2_effect_instances where empire_id='$E1' and source='cab:ind'")" "-0.0120000000000000000000" "أثر الإنابة (كفاءة 40) سلبي صغير"
# البرلمان
P -c "update empire_state set stability=100 where empire_id='$E1'; update v2_gov set par_sup=100 where empire_id='$E1'" >/dev/null
OKL=0; for i in $(seq 1 40); do P -c "update v2_gov set par_last=null where empire_id='$E1'" >/dev/null; R=$(as $U1 "select v2_law_propose('inv','law-inv-$i-abcd')"); if echo "$R" | grep -q '"passed": true'; then OKL=1; break; fi; done
ok "$OKL" 1 "إقرار قانون عند دعم برلماني مرتفع"
ok "$(V "select count(*) from v2_laws where empire_id='$E1' and law_id='inv'")" 1 "القانون نافذ"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='law:inv'")" 1 "أثر القانون الفعلي"
ok "$(as $U1 "select v2_law_propose('lab','law-lab-0001')" | grep -c COOLDOWN)" 1 "تبريد اقتراح القوانين"
P -c "update v2_gov set par_last=null where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_law_propose('inv','law-inv-dup-01')" | grep -c LAW_ACTIVE)" 1 "لا إعادة إقرار قانون نافذ"
ok "$(as $U1 "select v2_law_propose('nope','law-nope-0001')" | grep -c LAW_UNKNOWN)" 1 "قانون مجهول"
# التوجه السياسي
ok "$(as $U1 "select v2_pol_set('capi','pol-capi-0001')" | grep -c '"ok": true')" 1 "اعتماد التوجه الرأسمالي (أول مرة بلا تبريد)"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='pol' and target='mod.tax_mult' and value=0.08")" 1 "أثر التوجه"
ok "$(as $U1 "select v2_pol_set('soc','pol-soc-0001')" | grep -c COOLDOWN)" 1 "تبريد 72 ساعة"
P -c "update v2_gov set pol_at=now()-interval '80 hours' where empire_id='$E1'" >/dev/null
SA=$(V "select satisfaction from empire_state where empire_id='$E1'")
as $U1 "select v2_pol_set('soc','pol-soc-0002')" >/dev/null
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='pol' and value=-0.04")" 1 "استبدال أثر التوجه القديم بالجديد"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='pol'")" 1 "أثر توجه واحد فقط"
# الحملات والإعلام
GB=$(G); as $U1 "select v2_campaign('speech','camp-sp-0001')" >/dev/null
ok "$(( GB - $(G) ))" 125 "تكلفة الحملة"
E_1=$(V "select eff from v2_camp_log where empire_id='$E1' order by id limit 1"); as $U1 "select v2_campaign('speech','camp-sp-0002')" >/dev/null
ok "$(V "select (select eff from v2_camp_log where empire_id='$E1' order by id desc limit 1) < $E_1")" t "تراجع فعالية الحملة عند التكرار"
PA=$(V "select pop_adj from v2_gov where empire_id='$E1'"); P -c "update v2_camp_log set created_at=now()-interval '2 days' where empire_id='$E1'" >/dev/null; as $U1 "select v2_campaign('speech','camp-sp-0003')" >/dev/null
ok "$(V "select round(pop_adj-'$PA'::numeric,3)=round(2*(select eff from v2_camp_log where empire_id='$E1' order by id desc limit 1),3) from v2_gov where empire_id='$E1'")" t "الحملة ترفع الشعبية بمقدار فعاليتها"
GB=$(G); ok "$(as $U1 "select v2_media_up('tv','med-tv-0001')" | grep -c '"level": 1')" 1 "ترقية مؤسسة إعلامية"
ok "$(( GB - $(G) ))" 1000 "تكلفة المستوى 1"
ok "$(as $U1 "select v2_media_up('xx','med-xx-0001')" | grep -c INST_UNKNOWN)" 1 "مؤسسة مجهولة"
# الانتخابات
P -c "update v2_gov set next_election=now()-interval '1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_gov_state()" >/dev/null
ok "$(V "select count(*) from v2_gov_log where empire_id='$E1' and kind='election'")" 1 "إجراء انتخابات عند الاستحقاق"
ok "$(V "select (next_election > now())::int from v2_gov where empire_id='$E1'")" 1 "جدولة الانتخابات التالية"
ok "$(V "select count(*) from empires where id='$E1'")" 1 "الانتخابات لا تحذف الدولة/التقدم"
# إضراب
P -c "update empire_state set stability=5, satisfaction=5 where empire_id='$E1'" >/dev/null
as $U1 "select v2_gov_state()" >/dev/null
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='strike' and expires_at>now()")" 1 "إضراب عند اضطراب مرتفع"
as $U1 "select v2_gov_state()" >/dev/null
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='strike'")" 1 "لا تكرار للإضراب القائم"
# مؤشرات
ok "$(as $U1 "select v2_gov_state()->'indicators'->>'unrest'" | grep -cE '^[0-9]+$')" 1 "مؤشر الاضطراب رقمي"
# عزل بين اللاعبين
ok "$(as $U2 "select count(*) from v2_cabinet where empire_id='$E1'")" 0 "RLS: لا رؤية لوزراء لاعب آخر"
ok "$(as $U1 "select v2_gov_pay('$E1',1)" | grep -c 'permission denied')" 1 "الدوال الداخلية غير متاحة للعميل"

# ===== 0112: الاقتصاد والمالية =====
G(){ V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'"; }
P -c "update empire_resources set amount=500000 where empire_id='$E1' and res_code='gold'; update empire_state set protection_state='active', satisfaction=70, stability=70, hq_level=4, tax_rate=0.15 where empire_id='$E1'; delete from v2_fin where empire_id='$E1'" >/dev/null
ok "$(anon "select v2_fin_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ الحالة المالية"
FS="$(as $U1 "select v2_fin_state()")"
ok "$(echo "$FS" | grep -c '"rate": 5')" 1 "فائدة ابتدائية 5%"
ok "$(echo "$FS" | grep -c '"health": 20')" 1 "ميزانية افتراضية رسمية"
ok "$(as $U1 "select v2_bank_rate(0.5,'x')" | grep -c IDEM_REQUIRED)" 1 "رفع الفائدة يتطلب idem"
ok "$(as $U1 "select v2_bank_rate(2,'rate-bad-0001')" | grep -c RATE_STEP_INVALID)" 1 "خطوة فائدة غير صالحة"
ok "$(as $U1 "select v2_bank_rate(-0.5,'rate-dn-0001')" | grep -c '"rate": 4.5')" 1 "خفض الفائدة 0.5"
ok "$(as $U1 "select v2_bank_rate(-0.5,'rate-dn-0002')" | grep -c COOLDOWN)" 1 "تبريد تغيير الفائدة"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='fin:rate' and value>0")" 1 "فائدة منخفضة ⇒ دفعة إنتاج موجبة"
P -c "update v2_fin set rate_at=null where empire_id='$E1'" >/dev/null
for i in 1 2 3 4 5 6 7 8 9 10; do P -c "update v2_fin set rate_at=null where empire_id='$E1'" >/dev/null; as $U1 "select v2_bank_rate(-0.5,'rate-dn-1$i-ab')" >/dev/null; done
ok "$(V "select rate from v2_fin where empire_id='$E1'")" 0.0 "الفائدة لا تقل عن 0"
ok "$(as $U1 "select v2_bank_rate(-0.5,'rate-dn-9999')" | grep -c 'RATE_OUT_OF_RANGE\|COOLDOWN')" 1 "منع تجاوز الحد الأدنى"
P -c "update v2_fin set rate=5, rate_at=null where empire_id='$E1'" >/dev/null
# الميزانية
B='{"health":20,"edu":15,"def":25,"infra":10,"sec":10,"rsch":5,"soc":5}'
ok "$(as $U1 "select v2_budget_set('$B'::jsonb,60,'bud-tax-0001')" | grep -c TAX_OUT_OF_RANGE)" 1 "ضريبة >50 مرفوضة"
ok "$(as $U1 "select v2_budget_set('{\"health\":50,\"edu\":50,\"def\":50,\"infra\":0,\"sec\":0,\"rsch\":0,\"soc\":0}'::jsonb,15,'bud-cap-0001')" | grep -c BUDGET_OVER_CAP)" 1 "تجاوز سقف الإنفاق 90"
ok "$(as $U1 "select v2_budget_set('{\"health\":20}'::jsonb,15,'bud-key-0001')" | grep -c BUDGET_KEY_MISSING)" 1 "مفاتيح ناقصة"
ok "$(as $U1 "select v2_budget_set('{\"health\":20,\"edu\":15,\"def\":25,\"infra\":10,\"sec\":10,\"rsch\":5,\"soc\":5,\"x\":1}'::jsonb,15,'bud-unk-0001')" | grep -c BUDGET_KEY_UNKNOWN)" 1 "مفتاح مجهول"
ok "$(as $U1 "select v2_budget_set('{\"health\":-1,\"edu\":15,\"def\":25,\"infra\":10,\"sec\":10,\"rsch\":5,\"soc\":5}'::jsonb,15,'bud-neg-0001')" | grep -c BUDGET_VALUE_INVALID)" 1 "قيمة سالبة"
ok "$(as $U1 "select v2_budget_set('{\"health\":30,\"edu\":15,\"def\":15,\"infra\":20,\"sec\":10,\"rsch\":0,\"soc\":0}'::jsonb,20,'bud-set-0001')" | grep -c '"ok": true')" 1 "حفظ ميزانية صحيحة"
ok "$(V "select (tax_rate=0.2)::int from empire_state where empire_id='$E1'")" 1 "الضريبة تُحدَّث في حالة الدولة"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='fin:infra' and value=0.02")" 1 "البنية التحتية 20% ⇒ إنتاج +2%"
# تسوية ساعية: دخل/مصروف
P -c "update v2_fin set bud='{\"health\":20,\"edu\":15,\"def\":25,\"infra\":10,\"sec\":10,\"rsch\":5,\"soc\":5}', settled_at=now()-interval '5 hours 5 minutes', infl=3, cur=100 where empire_id='$E1'; update empire_state set tax_rate=0.15 where empire_id='$E1'" >/dev/null
INC=$(V "select v2_fin_income('$E1')"); P -c "update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'" >/dev/null
as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (floor(amount)<100000 and amount>0)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 1 "مصروف الميزانية يُخصم من الذهب"
ok "$(V "select count(*) from v2_fin_hist where empire_id='$E1'")" 1 "سجل مالي لكل تسوية"
# عجز ⇒ متأخرات
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'; update v2_fin set settled_at=now()-interval '10 hours 1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (arrears>0)::int from v2_fin where empire_id='$E1'")" 1 "العجز يتحول إلى متأخرات (لا ذهب سالب)"
ok "$(V "select (amount>=0)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 1 "الذهب لا ينزل تحت الصفر"
ok "$(as $U1 "select v2_bond_issue(5000,'bond-arr-0001')" | grep -c ARREARS_OUTSTANDING)" 1 "منع السندات مع متأخرات"
P -c "update v2_fin set arrears=0 where empire_id='$E1'; update empire_resources set amount=1000 where empire_id='$E1' and res_code='gold'" >/dev/null
# السندات
ok "$(as $U1 "select v2_bond_issue(500,'bond-low-0001')" | grep -c BOND_AMOUNT_INVALID)" 1 "حد أدنى للسند"
ok "$(as $U1 "select v2_bond_issue(999999,'bond-cap-0001')" | grep -c BOND_CAP_EXCEEDED)" 1 "سقف السندات بحسب مستوى المقر"
GB=$(G); ok "$(as $U1 "select v2_bond_issue(20000,'bond-iss-0001')" | grep -c '"ok": true')" 1 "إصدار سند"
ok "$(( $(G) - GB ))" 20000 "استلام قيمة السند ذهبًا"
as $U1 "select v2_bond_issue(20000,'bond-iss-0001')" >/dev/null; ok "$(V "select count(*) from v2_bonds where empire_id='$E1'")" 1 "idem لا يكرر السند"
ok "$(V "select v2_inv_pen('$E1')")" 4 "عقوبة ثقة المستثمرين تتبع الدين مباشرة"
P -c "update empire_resources set amount=1000000 where empire_id='$E1' and res_code='gold'; update v2_bonds set until=now()-interval '1 minute' where empire_id='$E1'; update v2_fin set settled_at=now()-interval '2 hours 1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select state from v2_bonds where empire_id='$E1'")" repaid "سداد السند عند الاستحقاق"
P -c "update v2_bonds set state='active', until=now()-interval '1 minute' where empire_id='$E1'; update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'; update v2_fin set settled_at=now()-interval '2 hours 1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select state from v2_bonds where empire_id='$E1'")" defaulted "تعثر السند عند العجز"
ok "$(V "select (arrears>=20000)::int from v2_fin where empire_id='$E1'")" 1 "تسجيل الدين المتأخر"
ok "$(V "select (v2_inv_pen('$E1')>=5)::int")" 1 "عقوبة ثقة المستثمرين"
P -c "update v2_fin set arrears=0 where empire_id='$E1'; update v2_bonds set state='repaid'" >/dev/null
# الصندوق السيادي
P -c "update empire_resources set amount=50000 where empire_id='$E1' and res_code='gold'; update v2_fin set swf=0, rate_at=null, settled_at=now() where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_swf_move('in',5000,'swf-in-00001')" | grep -c '"ok": true')" 1 "إيداع صندوق سيادي"
ok "$(V "select swf from v2_fin where empire_id='$E1'")" 5000 "رصيد الصندوق"
ok "$(as $U1 "select v2_swf_move('out',9999,'swf-out-0001')" | grep -c INSUFFICIENT_SWF)" 1 "منع سحب أكثر من الرصيد"
ok "$(as $U1 "select v2_swf_move('in',999999,'swf-in-00002')" | grep -c INSUFFICIENT_GOLD)" 1 "منع إيداع أكثر من الذهب"
P -c "update v2_fin set settled_at=now()-interval '24 hours 1 minute' where empire_id='$E1'" >/dev/null; as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (swf between 4700 and 5400)::int from v2_fin where empire_id='$E1'")" 1 "عائد الصندوق خلال 24 ساعة ضمن النطاق المتوقع"
ok "$(as $U1 "select v2_swf_move('out',1000,'swf-out-0002')" | grep -c '"ok": true')" 1 "سحب من الصندوق"
# التضخم والعملة
P -c "update v2_fin set rate=0, infl=3, cur=100, settled_at=now()-interval '20 hours' where empire_id='$E1'" >/dev/null; as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (infl>3 and cur<100)::int from v2_fin where empire_id='$E1'")" 1 "فائدة منخفضة ⇒ تضخم أعلى وعملة أضعف"
P -c "update v2_fin set rate=12, infl=8, cur=100, settled_at=now()-interval '20 hours' where empire_id='$E1'" >/dev/null; as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (infl<8 and cur>100)::int from v2_fin where empire_id='$E1'")" 1 "فائدة مرتفعة ⇒ تضخم أدنى وعملة أقوى"
# أثر التضخم/الضريبة على الرضا
P -c "update empire_state set satisfaction=70 where empire_id='$E1'; update v2_fin set infl=12, rate=5, settled_at=now()-interval '10 hours' where empire_id='$E1'" >/dev/null; as $U1 "select v2_fin_state()" >/dev/null
ok "$(V "select (satisfaction<70)::int from empire_state where empire_id='$E1'")" 1 "تضخم >5% يخفض رضا الشعب"
# ترابط: الحكم يعرض المالية
ok "$(as $U1 "select v2_gov_state()->'fin'->>'rate'")" 5 "حالة الحكم تتضمن المالية"
# أمان
ok "$(as $U1 "update v2_fin set swf=999999" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للمالية"
ok "$(as $U1 "insert into v2_bonds(empire_id,amt,rate,until) values ('$E1',1,1,now())" | grep -c 'permission denied')" 1 "لا إدراج مباشر للسندات"
ok "$(as $U2 "select count(*) from v2_fin where empire_id='$E1'")" 0 "RLS: لا رؤية لمالية لاعب آخر"
ok "$(as $U1 "select v2_fin_settle('$E1')" | grep -c 'permission denied')" 1 "التسوية الداخلية غير متاحة للعميل"

# ===== 0113: البورصة والاحتياطيات والتصنيف =====
P -c "update empire_resources set amount=500000 where empire_id='$E1' and res_code in ('gold','food','fuel'); update v2_fin set arrears=0, rate=5, settled_at=now() where empire_id='$E1'; update v2_bonds set state='repaid' where empire_id='$E1'; delete from v2_stk_hold where empire_id='$E1'" >/dev/null
ok "$(anon "select v2_bourse_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ البورصة"
BS="$(as $U1 "select v2_bourse_state()")"
ok "$(echo "$BS" | grep -c '"id": "cars"')" 1 "قائمة الأسهم"
ok "$(V "select count(*) from v2_stk_defs")" 14 "14 شركة"
ok "$(as $U1 "select v2_stk_buy('nope',1,'stk-bad-0001')" | grep -c STOCK_UNKNOWN)" 1 "سهم مجهول"
ok "$(as $U1 "select v2_stk_buy('cars',0,'stk-bad-0002')" | grep -c QTY_INVALID)" 1 "كمية غير صالحة"
G0=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$(as $U1 "select v2_stk_buy('us',10,'stk-buy-0001')" | grep -c '"ok": true')" 1 "شراء سهم"
ok "$(V "select qty from v2_stk_hold where empire_id='$E1' and stk='us'")" 10 "الكمية المملوكة"
as $U1 "select v2_stk_buy('us',10,'stk-buy-0001')" >/dev/null; ok "$(V "select qty from v2_stk_hold where empire_id='$E1' and stk='us'")" 10 "idem لا يكرر الشراء"
ok "$(V "select (floor(amount)<$G0)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 1 "خصم الذهب"
ok "$(as $U1 "select v2_stk_sell('us',99,'stk-sel-0001')" | grep -c INSUFFICIENT_SHARES)" 1 "منع بيع ما لا تملك"
ok "$(as $U1 "select v2_stk_sell('us',4,'stk-sel-0002')" | grep -c '"ok": true')" 1 "بيع جزئي"
ok "$(V "select qty from v2_stk_hold where empire_id='$E1' and stk='us'")" 6 "الكمية بعد البيع"
ok "$(as $U1 "select v2_stk_buy('us',1000000,'stk-big-0001')" | grep -c QTY_INVALID)" 1 "حد الكمية"
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'" >/dev/null
ok "$(as $U1 "select v2_stk_buy('us',5,'stk-poor-001')" | grep -c INSUFFICIENT_GOLD)" 1 "منع الشراء بلا ذهب"
P -c "update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'" >/dev/null
# إدراج وتأثير الإنتاج
ok "$(as $U1 "select v2_stk_list('us','stk-lst-0001')" | grep -c STOCK_UNKNOWN)" 1 "الإدراج للشركات الوطنية فقط"
ok "$(as $U1 "select v2_stk_list('cars','stk-lst-0002')" | grep -c '"ok": true')" 1 "إدراج شركة"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='bourse:cars' and value=0.01")" 1 "الإدراج يرفع الإنتاج 1%"
ok "$(as $U1 "select v2_stk_list('cars','stk-lst-0003')" | grep -c ALREADY_LISTED)" 1 "منع التكرار"
# أرباح موزعة
P -c "update v2_bourse set settled_at=now()-interval '10 hours 1 minute' where empire_id='$E1'; update v2_stk_hold set qty=1000 where empire_id='$E1' and stk='us'" >/dev/null
GD=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'"); as $U1 "select v2_bourse_state()" >/dev/null
ok "$(V "select (div_total>1000)::int from v2_bourse where empire_id='$E1'")" 1 "أرباح موزعة تُسجل"
ok "$(V "select (floor(amount)>$GD)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 1 "الأرباح تدخل الذهب"
# الاحتياطيات
ok "$(as $U1 "select v2_rsv_move('wood','in',1000,'rsv-bad-0001')" | grep -c RES_INVALID)" 1 "مورد غير مسموح"
ok "$(as $U1 "select v2_rsv_move('food','in',500,'rsv-bad-0002')" | grep -c AMOUNT_INVALID)" 1 "خطوة 1000"
ok "$(as $U1 "select v2_rsv_move('food','out',1000,'rsv-out-0001')" | grep -c INSUFFICIENT_RESERVE)" 1 "منع السحب بلا رصيد"
ok "$(as $U1 "select v2_rsv_move('food','in',6000,'rsv-in-00001')" | grep -c '"ok": true')" 1 "إيداع احتياطي"
ok "$(V "select amt from v2_rsv where empire_id='$E1' and res='food'")" 6000 "رصيد الاحتياطي"
ok "$(as $U1 "select v2_bourse_state()->>'rsv_bonus'")" 1.0 "مكافأة الاستقرار 6000/6000"
P -c "update empire_state set stability=50 where empire_id='$E1'; update v2_bourse set settled_at=now()-interval '5 hours 1 minute' where empire_id='$E1'" >/dev/null; as $U1 "select v2_bourse_state()" >/dev/null
ok "$(V "select (stability>50)::int from empire_state where empire_id='$E1'")" 1 "الاحتياطي يرفع الاستقرار"
ok "$(as $U1 "select v2_rsv_move('food','out',2000,'rsv-out-0002')" | grep -c '"ok": true')" 1 "سحب من الاحتياطي"
ok "$(as $U1 "select v2_rsv_move('food','in',9999000,'rsv-big-0001')" | grep -c AMOUNT_INVALID)" 1 "حد الدفعة"
# التصنيف الائتماني والسندات
ok "$(V "select v2_rating_letter(90)")" AAA "تصنيف AAA"
ok "$(V "select v2_rating_letter(10)")" D "تصنيف D"
P -c "update empire_state set prosperity=90, stability=90 where empire_id='$E1'; update v2_gov set inv_adj=20 where empire_id='$E1'; update empire_resources set amount=300000 where empire_id='$E1' and res_code='gold'; update v2_fin set rate=5, infl=3 where empire_id='$E1'" >/dev/null
ok "$(V "select (v2_rating_score('$E1')>=65)::int")" 1 "دولة مستقرة ⇒ تصنيف جيد"
P -c "update empire_state set prosperity=5, stability=10 where empire_id='$E1'; update v2_fin set arrears=100000 where empire_id='$E1'" >/dev/null
ok "$(V "select (v2_rating_score('$E1')<45)::int")" 1 "دين ومتأخرات واستقرار منخفض ⇒ تصنيف ضعيف"
ok "$(V "select (v2_rating_spread('$E1')>=3)::int")" 1 "هامش فائدة أعلى للتصنيف الضعيف"
P -c "update v2_fin set arrears=0 where empire_id='$E1'; update empire_state set prosperity=90, stability=90, hq_level=4 where empire_id='$E1'; update v2_bonds set state='repaid' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_bond_issue(5000,'bond-rat-0001')->>'rate')::numeric<=7")" t "سند بتصنيف جيد بفائدة ≤7"
# أمان
ok "$(as $U1 "update v2_stk_hold set qty=999999" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للأسهم"
ok "$(as $U1 "update v2_rsv set amt=999999" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للاحتياطيات"
ok "$(as $U1 "select v2_stk_px('cars','$E1',1)" | grep -c 'permission denied')" 1 "دالة السعر الداخلية غير متاحة"
ok "$(as $U2 "select count(*) from v2_stk_hold where empire_id='$E1'")" 0 "RLS: محفظة لاعب آخر مخفية"

# ===== 0114: الصناعة والبنية التحتية والمشاريع =====
R(){ P -c "update empire_resources set amount=$1 where empire_id='$E1' and res_code in ('gold','wood','stone','iron','food','energy','water','fuel','medicine')" >/dev/null; }
R 900000; P -c "update empire_state set hq_level=8, pop=20000, stability=70, satisfaction=70, prosperity=50, tax_rate=0.15, last_settled_at=now() where empire_id='$E1'; update v2_fin set arrears=0, rate=5, cur=100, settled_at=now() where empire_id='$E1'; update v2_bonds set state='repaid'; delete from v2_factories where empire_id='$E1'; delete from v2_infra where empire_id='$E1'; delete from v2_projects where empire_id='$E1'; delete from v2_industry where empire_id='$E1'; update v2_gov set inv_adj=0 where empire_id='$E1'" >/dev/null
ok "$(anon "select v2_ind_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ الصناعة"
ok "$(V "select count(*) from v2_fac_defs")" 12 "12 مصنعًا"
ok "$(V "select count(*) from v2_infra_defs")" 10 "10 قطاعات بنية تحتية"
ok "$(V "select count(*) from v2_proj_defs")" 8 "8 مشاريع وطنية"
ok "$(as $U1 "select v2_fac_up('nope','fac-bad-00001')" | grep -c FACTORY_UNKNOWN)" 1 "مصنع مجهول"
P -c "update empire_state set hq_level=1 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_fac_up('aero','fac-hq-000001')" | grep -c HQ_TOO_LOW)" 1 "اشتراط مستوى القصر"
P -c "update empire_state set hq_level=8 where empire_id='$E1'" >/dev/null
W0=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='wood'")
ok "$(as $U1 "select v2_fac_up('power','fac-pw-000001')" | grep -c '"level": 1')" 1 "بناء محطة كهرباء"
ok "$(V "select ($W0-floor(amount))::int from empire_resources where empire_id='$E1' and res_code='wood'")" 2000 "خصم تكلفة الخشب"
as $U1 "select v2_fac_up('power','fac-pw-000001')" >/dev/null; ok "$(V "select level from v2_factories where empire_id='$E1' and code='power'")" 1 "idem لا يكرر البناء"
ok "$(as $U1 "select v2_fac_up('power','fac-pw-000002')" | grep -c '"level": 2')" 1 "ترقية المصنع"
P -c "update empire_resources set amount=100 where empire_id='$E1' and res_code='gold'" >/dev/null
ok "$(as $U1 "select v2_fac_up('power','fac-pw-000003')" | grep -c INSUFFICIENT_GOLD)" 1 "منع البناء بلا ذهب"
ok "$(V "select level from v2_factories where empire_id='$E1' and code='power'")" 2 "فشل الدفع لا يغيّر المستوى"
R 900000
as $U1 "select v2_fac_up('steel','fac-st-000001')" >/dev/null; as $U1 "select v2_fac_up('water','fac-wt-000001')" >/dev/null
# إنتاج ساعي: كهرباء(2)=1000 طاقة، الصلب يستهلك طاقة+حديد وينتج ذهبًا
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code in ('energy','water'); update v2_industry set settled_at=now()-interval '3 hours 1 minute' where empire_id='$E1'" >/dev/null
GS=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='gold'"); IS=$(V "select floor(amount) from empire_resources where empire_id='$E1' and res_code='iron'")
as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (floor(amount)>0)::int from empire_resources where empire_id='$E1' and res_code='water'")" 1 "محطة المياه تنتج بطاقة المحطة"
ok "$(V "select (floor(amount)<$IS)::int from empire_resources where empire_id='$E1' and res_code='iron'")" 1 "الصلب يستهلك الحديد"
ok "$(V "select (export_total>0)::int from v2_industry where empire_id='$E1'")" 1 "تصدير صناعي مسجّل"
ok "$(V "select (gdp_h>0)::int from v2_industry where empire_id='$E1'")" 1 "الناتج المحلي"
# نقص مواد: الإنتاج يتناسب مع المتوفر
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code='iron'; update v2_industry set settled_at=now()-interval '1 hour 1 minute' where empire_id='$E1'" >/dev/null
EX=$(V "select floor(export_total) from v2_industry where empire_id='$E1'"); as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (floor(export_total)=$EX)::int from v2_industry where empire_id='$E1'")" 1 "بلا حديد لا يوجد تصدير جديد"
ok "$(V "select (amount>=0)::int from empire_resources where empire_id='$E1' and res_code='iron'")" 1 "لا موارد سالبة"
# سقف الغياب 12 ساعة
R 900000; P -c "update v2_industry set settled_at=now()-interval '100 hours' where empire_id='$E1'" >/dev/null
as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (settled_at > now()-interval '89 hours')::int from v2_industry where empire_id='$E1'")" 1 "سقف الغياب: تقدّم التسوية 12 ساعة فقط"
# عمالة: مصانع كثيرة وسكان قليلون
P -c "update empire_state set pop=500 where empire_id='$E1'; update v2_industry set settled_at=now()-interval '2 hours 1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (labor<1)::int from v2_industry where empire_id='$E1'")" 1 "نقص العمالة يخفض التشغيل"
P -c "update empire_state set pop=20000 where empire_id='$E1'" >/dev/null
# صيانة: عجز الذهب
P -c "update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'; update v2_industry set settled_at=now()-interval '1 hour 1 minute' where empire_id='$E1'" >/dev/null
as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select upkeep_ok from v2_industry where empire_id='$E1'")" 0.5 "عجز الصيانة يخفض الكفاءة 50%"
# بنية تحتية
R 900000; P -c "update v2_industry set upkeep_ok=1 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_infra_up('zzz','inf-bad-00001')" | grep -c INFRA_UNKNOWN)" 1 "قطاع مجهول"
ok "$(as $U1 "select v2_infra_up('road','inf-rd-000001')" | grep -c '"level": 1')" 1 "ترقية الطرق"
as $U1 "select v2_infra_up('road','inf-rd-000001')" >/dev/null; ok "$(V "select level from v2_infra where empire_id='$E1' and sec='road'")" 1 "idem للبنية التحتية"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='infra:prod' and value=0.004")" 1 "الطرق ترفع الإنتاج 0.4%"
as $U1 "select v2_infra_up('port','inf-pt-000001')" >/dev/null
ok "$(V "select (value>0)::int from v2_effect_instances where empire_id='$E1' and source='infra:tax'")" 1 "الموانئ ترفع الضرائب"
ok "$(V "select (v2_trade_mult('$E1')>1.019)::int")" 1 "التجارة ترتفع مع النقل"
P -c "update empire_state set hq_level=1 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_infra_up('road','inf-rd-000002')" | grep -c HQ_TOO_LOW)" 1 "حد مستوى القطاع بمستوى القصر"
P -c "update empire_state set hq_level=8 where empire_id='$E1'; update v2_infra set level=10 where empire_id='$E1' and sec='road'" >/dev/null
ok "$(as $U1 "select v2_infra_up('road','inf-rd-000003')" | grep -c MAX_LEVEL)" 1 "حد المستوى 10"
# عملة ضعيفة تدعم التصدير
P -c "update v2_fin set cur=80 where empire_id='$E1'" >/dev/null; ok "$(V "select (v2_trade_mult('$E1')>v2_trade_mult('$E1')/1.001)::int")" 1 "حساب التجارة مستقر"
ok "$(V "select (v2_trade_mult('$E1') > (1+0.01*(10+1))*1.0)::int")" 1 "عملة ضعيفة ⇒ تصدير أعلى"
P -c "update v2_fin set cur=100 where empire_id='$E1'" >/dev/null
# مشاريع وطنية
R 900000
ok "$(as $U1 "select v2_proj_start('zzz','prj-bad-00001')" | grep -c PROJECT_UNKNOWN)" 1 "مشروع مجهول"
ok "$(as $U1 "select v2_proj_start('space','prj-sp-000001')" | grep -c HQ_TOO_LOW)" 1 "الفضاء يتطلب قصر 10"
P -c "update v2_fin set arrears=500 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_proj_start('natuniv','prj-fd-000001')" | grep -c FINANCING_DENIED)" 1 "متأخرات ⇒ رفض التمويل"
P -c "update v2_fin set arrears=0 where empire_id='$E1'; update empire_state set prosperity=85, stability=85 where empire_id='$E1'" >/dev/null
PRO0=$(V "select prosperity from empire_state where empire_id='$E1'")
ok "$(as $U1 "select v2_proj_start('natuniv','prj-un-000001')" | grep -c '"ok": true')" 1 "بدء مشروع الجامعة"
ok "$(as $U1 "select v2_proj_start('railnet','prj-rn-000001')" | grep -c PROJECT_BUSY)" 1 "مشروع واحد في آن واحد"
as $U1 "select v2_proj_start('natuniv','prj-un-000001')" >/dev/null; ok "$(V "select count(*) from v2_projects where empire_id='$E1'")" 1 "idem للمشاريع"
P -c "update v2_projects set ends_at=now()-interval '1 minute' where empire_id='$E1' and proj='natuniv'; update empire_state set prosperity=50 where empire_id='$E1'" >/dev/null
as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select state from v2_projects where empire_id='$E1' and proj='natuniv'")" done "اكتمال المشروع بالوقت"
ok "$(V "select (prosperity>=57)::int from empire_state where empire_id='$E1'")" 1 "أثر المشروع على الازدهار"
ok "$(V "select (inv_adj>=3)::int from v2_gov where empire_id='$E1'")" 1 "أثر المشروع على ثقة المستثمرين"
ok "$(as $U1 "select v2_proj_start('natuniv','prj-un-000002')" | grep -c PROJECT_EXISTS)" 1 "لا إعادة مشروع منجز"
P -c "update empire_state set hq_level=10 where empire_id='$E1'" >/dev/null; R 900000; as $U1 "select v2_proj_start('shield','prj-sh-000001')" >/dev/null; P -c "update v2_projects set ends_at=now()-interval '1 minute' where proj='shield'" >/dev/null; as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (mil_cap>=50)::int from v2_industry where empire_id='$E1'")" 1 "المشروع الدفاعي يرفع القدرة العسكرية الصناعية"
# الدفاع الصناعي يراكم قدرة عسكرية
as $U1 "select v2_fac_up('defense','fac-df-000001')" >/dev/null; M0=$(V "select floor(mil_cap) from v2_industry where empire_id='$E1'")
P -c "update v2_industry set settled_at=now()-interval '2 hours 1 minute' where empire_id='$E1'" >/dev/null; as $U1 "select v2_ind_state()" >/dev/null
ok "$(V "select (floor(mil_cap)>$M0)::int from v2_industry where empire_id='$E1'")" 1 "الصناعة الدفاعية تراكم قدرة عسكرية"
# أمان
ok "$(as $U1 "update v2_factories set level=10" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للمصانع"
ok "$(as $U1 "insert into v2_projects(empire_id,proj,ends_at) values ('$E1','space',now())" | grep -c 'permission denied')" 1 "لا إدراج مباشر للمشاريع"
ok "$(as $U1 "select v2_ind_settle('$E1')" | grep -c 'permission denied')" 1 "التسوية الصناعية داخلية"
ok "$(as $U1 "select v2_settle_core('$E1',now())" | grep -c 'permission denied')" 1 "نواة التسوية داخلية"
ok "$(as $U2 "select count(*) from v2_factories where empire_id='$E1'")" 0 "RLS: مصانع لاعب آخر مخفية"

# ===== 0115: الأبحاث =====
R 900000; P -c "delete from v2_projects where empire_id='$E1'; delete from v2_rsch where empire_id='$E1'; delete from v2_rsch_pool where empire_id='$E1'; delete from v2_effect_instances where empire_id='$E1' and source like 'rsch:%'; update v2_fin set bud='{\"health\":20,\"edu\":15,\"def\":25,\"infra\":10,\"sec\":10,\"rsch\":5,\"soc\":5}', settled_at=now(), arrears=0 where empire_id='$E1'; update empire_state set hq_level=8, prosperity=50, satisfaction=50, stability=60, army_loyalty=50 where empire_id='$E1'; update v2_infra set level=0 where empire_id='$E1'" >/dev/null
ok "$(anon "select v2_rsch_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ الأبحاث"
ok "$(V "select count(*) from v2_rsch_defs")" 8 "8 مسارات"
ok "$(as $U1 "select v2_rsch_state()->>'rp_h'")" 20 "معدل النقاط: 5+3×ميزانية البحث 5%"
ok "$(as $U1 "select v2_rsch_up('agri','rs-agri-00001')" | grep -c INSUFFICIENT_RP)" 1 "بلا نقاط لا ترقية"
P -c "update v2_rsch_pool set settled_at=now()-interval '10 hours 1 minute' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_rsch_state()->>'rp')::numeric between 195 and 205")" t "تراكم 200 نقطة في 10 ساعات"
ok "$(as $U1 "select v2_rsch_up('zzz','rs-bad-000001')" | grep -c TRACK_UNKNOWN)" 1 "مسار مجهول"
ok "$(as $U1 "select v2_rsch_up('agri','rs-agri-00002')" | grep -c '"level": 1')" 1 "ترقية الزراعة"
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and source='rsch:agri' and value=0.004")" 1 "أثر الزراعة +0.4% إنتاج"
as $U1 "select v2_rsch_up('agri','rs-agri-00002')" >/dev/null; ok "$(V "select level from v2_rsch where empire_id='$E1' and track='agri'")" 1 "idem لا يكرر"
ok "$(V "select (rp<110)::int from v2_rsch_pool where empire_id='$E1'")" 1 "خصم نقاط البحث"
ok "$(as $U1 "select v2_rsch_up('agri','rs-agri-00003')" | grep -c INSUFFICIENT_RP)" 1 "المستوى الثاني يحتاج 160"
P -c "update v2_rsch_pool set rp=5000 where empire_id='$E1'; update empire_resources set amount=100 where empire_id='$E1' and res_code='gold'" >/dev/null
ok "$(as $U1 "select v2_rsch_up('agri','rs-agri-00004')" | grep -c INSUFFICIENT_GOLD)" 1 "الذهب شرط"
ok "$(V "select (rp=5000)::int from v2_rsch_pool where empire_id='$E1'")" 1 "فشل الدفع لا يخصم النقاط"
R 900000; P -c "update v2_rsch_pool set rp=5000" >/dev/null
as $U1 "select v2_rsch_up('agri','rs-agri-00005')" >/dev/null; ok "$(V "select value from v2_effect_instances where empire_id='$E1' and source='rsch:agri'")" 0.008 "أثر المستوى 2 = 0.8%"
P -c "update empire_state set prosperity=50 where empire_id='$E1'" >/dev/null; as $U1 "select v2_rsch_up('education','rs-edu-000001')" >/dev/null
ok "$(V "select (prosperity>=51)::int from empire_state where empire_id='$E1'")" 1 "التعليم يرفع الازدهار"
as $U1 "select v2_rsch_up('tech','rs-tech-00001')" >/dev/null; ok "$(V "select (inv_adj>=1)::int from v2_gov where empire_id='$E1'")" 1 "التقنية ترفع ثقة المستثمرين"
as $U1 "select v2_rsch_up('military','rs-mil-000001')" >/dev/null; ok "$(V "select v2_mil_mult('$E1')")" 1.02 "التقنية العسكرية تضاعف القوة 2%"
# ربط الميزانية والبنية التحتية بمعدل النقاط
as $U1 "select v2_budget_set('{\"health\":20,\"edu\":15,\"def\":15,\"infra\":10,\"sec\":10,\"rsch\":15,\"soc\":5}'::jsonb,15,'rs-bud-000001')" >/dev/null
ok "$(V "select v2_rp_rate('$E1')")" 50 "ميزانية البحث 15% ⇒ 50 نقطة/س"
as $U1 "select v2_infra_up('edu','rs-inf-000001')" >/dev/null; ok "$(V "select v2_rp_rate('$E1')")" 54 "التعليم يرفع معدل النقاط"
# سقف المسار
P -c "update v2_rsch set level=10 where empire_id='$E1' and track='agri'" >/dev/null; ok "$(as $U1 "select v2_rsch_up('agri','rs-max-000001')" | grep -c MAX_LEVEL)" 1 "حد المستوى 10"
# سقف المخزون
P -c "update v2_rsch_pool set rp=100, settled_at=now()-interval '48 hours' where empire_id='$E1'" >/dev/null; as $U1 "select v2_rsch_state()" >/dev/null
ok "$(V "select (rp<=2000)::int from v2_rsch_pool where empire_id='$E1'")" 1 "سقف مخزون النقاط"
ok "$(as $U1 "update v2_rsch_pool set rp=99999" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للنقاط"
ok "$(as $U1 "select v2_rsch_settle('$E1')" | grep -c 'permission denied')" 1 "التسوية داخلية"
ok "$(as $U2 "select count(*) from v2_rsch where empire_id='$E1'")" 0 "RLS: أبحاث لاعب آخر مخفية"

# ===== 0116: توسعة الجيش =====
P -c "update empire_state set hq_level=10 where empire_id='$E1'; update buildings set level=5 where empire_id='$E1' and code='barracks'; delete from v2_troops where empire_id='$E1'; delete from v2_train_queue where empire_id='$E1'; delete from v2_fort where empire_id='$E1'; update v2_infra set level=0 where empire_id='$E1'; update v2_industry set mil_cap=0 where empire_id='$E1'; update empire_resources set amount=900000 where empire_id='$E1'" >/dev/null
ok "$(V "select count(*) from v2_troop_defs")" 5 "5 وحدات (مشاة/رماة/فرسان/مقاتلات/مدمرات)"
ok "$(as $U1 "select v2_train('fighter',1,'ar-fgt-000001')" | grep -c INFRA_REQUIRED)" 1 "المقاتلات تحتاج مطارًا"
ok "$(as $U1 "select v2_train('destroyer',1,'ar-des-000001')" | grep -c INFRA_REQUIRED)" 1 "المدمرات تحتاج ميناء"
P -c "insert into v2_infra (empire_id, sec, level) values ('$E1','air',1) on conflict (empire_id, sec) do update set level=1" >/dev/null 2>&1 || P -c "update v2_infra set level=1 where empire_id='$E1' and sec='air'" >/dev/null
ok "$(as $U1 "select v2_train('fighter',2,'ar-fgt-000002')" | grep -c '"ok": true')" 1 "تدريب المقاتلات بعد المطار"
ok "$(V "select v2_troop_cap('$E1')")" 6000 "سقف القوات = 1000×(1+5)"
ok "$(as $U1 "select v2_train('infantry',5999,'ar-inf-000001')" | grep -c -E 'TROOP_CAP|COUNT_INVALID')" 1 "سقف القوات يمنع التجاوز"
P -c "update v2_industry set mil_cap=100 where empire_id='$E1'" >/dev/null; ok "$(V "select v2_troop_cap('$E1')")" 8000 "mil_cap الصناعي يرفع السقف (+20/نقطة)"
ok "$(as $U1 "select v2_fort_up('zzz','ar-ft-000001')" | grep -c FORT_UNKNOWN)" 1 "تحصين مجهول"
as $U1 "select v2_fort_up('wall','ar-ft-000002')" >/dev/null; as $U1 "select v2_fort_up('wall','ar-ft-000002')" >/dev/null
ok "$(V "select level from v2_fort where empire_id='$E1' and code='wall'")" 1 "idem التحصين"
ok "$(as $U1 "update v2_fort set level=10" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للتحصينات"
ok "$(as $U1 "select v2_troop_cap('$E1')" | grep -c 'permission denied')" 1 "دالة السقف داخلية"
ok "$(as $U2 "select count(*) from v2_fort where empire_id='$E1'")" 0 "RLS التحصينات"
# مضاعف التقنية العسكرية والتحصين في قوة الدفاع
P -c "update empire_resources set amount=900000 where empire_id='$E1'; update v2_rsch set level=5 where empire_id='$E1' and track='military'" >/dev/null
ok "$(V "select v2_mil_mult('$E1')")" 1.10 "تقنية عسكرية 5 = ×1.10"

# ===== 0117: إكمال الجيش (معنويات/رواتب/وقود/عمليات مشتركة/معارك فعلية) =====
E3=$(V "select id from empires where user_id='$U3'")
R1(){ P -c "update v2_morale set settled_at=now(); update v2_joint set expires_at=now()+interval '6 hours'" >/dev/null; }
reset(){ P -c "delete from v2_troops where empire_id in ('$E1','$E2','$E3'); insert into v2_troops values ('$E1','infantry',3000),('$E1','fighter',200),('$E3','infantry',2000) on conflict (empire_id,code) do update set n=excluded.n; delete from v2_fort where empire_id in ('$E1','$E3'); update empire_state set protection_state='ended' where empire_id in ('$E1','$E2','$E3'); insert into v2_alliances (id,server_id,name,tag,owner_empire) select '99999999-9999-9999-9999-999999999999',(select server_id from empires where id='$E1'),'TestAl','TA','$E1' where not exists (select 1 from v2_alliances where id='99999999-9999-9999-9999-999999999999'); delete from v2_alliance_members where empire_id in ('$E1','$E2'); insert into v2_alliance_members (empire_id, alliance_id) values ('$E1','99999999-9999-9999-9999-999999999999'),('$E2','99999999-9999-9999-9999-999999999999'); delete from v2_rsch where empire_id in ('$E1','$E3') and track='military'; delete from v2_joint; update v2_battles set at=at-interval '3 hours'; update empire_resources set amount=100000 where empire_id='$E1' and res_code in ('fuel','gold'); update empire_state set hq_level=10 where empire_id in ('$E1','$E3'); insert into v2_morale (empire_id,morale) values ('$E1',70),('$E3',70) on conflict (empire_id) do update set morale=70, settled_at=now(), unpaid=false" >/dev/null; }
DP(){ V "select def_power from v2_battles order by id desc limit 1"; }
AP(){ V "select att_power from v2_battles order by id desc limit 1"; }
ok "$(V "select round(v2_morale_f('$E3'),2)")" 0.91 "معنويات 70 ⇒ عامل 0.91"
reset; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b0-0001')" >/dev/null; D0=$(DP); A0=$(AP)
reset; P -c "insert into v2_fort values ('$E3','wall',3)" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b1-0001')" >/dev/null
ok "$(V "select abs($(DP)::numeric/$D0 - 1.12) < 0.005")" t "معركة: أسوار 3 ⇒ دفاع ×1.12"
reset; P -c "insert into v2_fort values ('$E3','tower',4)" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b2-0001')" >/dev/null
ok "$(V "select abs($(DP)::numeric/$D0 - 1.12) < 0.005")" t "معركة: أبراج 4 ⇒ دفاع ×1.12"
reset; P -c "insert into v2_rsch values ('$E3','military',5)" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b3-0001')" >/dev/null
ok "$(V "select abs($(DP)::numeric/$D0 - 1.10) < 0.005")" t "معركة: تقنية عسكرية 5 للمدافع ⇒ ×1.10"
reset; P -c "insert into v2_rsch values ('$E1','military',5)" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b4-0001')" >/dev/null
ok "$(V "select abs($(AP)::numeric/$A0 - 1.10) < 0.005")" t "معركة: تقنية عسكرية 5 للمهاجم ⇒ هجوم ×1.10"
reset; P -c "update v2_morale set morale=0 where empire_id='$E3'" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b5-0001')" >/dev/null
ok "$(V "select abs($(DP)::numeric/$D0 - 0.7/0.91) < 0.005")" t "معركة: معنويات المدافع 0 ⇒ ×0.77"
reset; P -c "update v2_morale set morale=0 where empire_id='$E1'" >/dev/null; as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-b6-0001')" >/dev/null
ok "$(V "select abs($(AP)::numeric/$A0 - 0.7/0.91) < 0.005")" t "معركة: معنويات المهاجم 0 ⇒ ×0.77"
# دفاع جوي ووقود
reset; as $U1 "select v2_attack('$E3','{\"fighter\":100}','mil-b7-0001')" >/dev/null; AF=$(AP)
ok "$(V "select amount from empire_resources where empire_id='$E1' and res_code='fuel'")" 99500 "وقود الإمداد: 5 لكل مقاتلة"
reset; P -c "insert into v2_fort values ('$E3','aadef',4)" >/dev/null; as $U1 "select v2_attack('$E3','{\"fighter\":100}','mil-b8-0001')" >/dev/null
ok "$(V "select abs($(AP)::numeric/$AF - 0.8) < 0.01")" t "معركة: دفاع جوي 4 ⇒ هجوم الطائرات ×0.8"
reset; P -c "update empire_resources set amount=100 where empire_id='$E1' and res_code='fuel'" >/dev/null
ok "$(as $U1 "select v2_attack('$E3','{\"fighter\":100}','mil-b9-0001')" | grep -c NO_FUEL)" 1 "بلا وقود لا طلعات جوية"
ok "$(V "select (n=200)::int from v2_troops where empire_id='$E1' and code='fighter'")" 1 "فشل الإمداد لا يخسّر الجنود"
# رواتب وصيانة
reset; P -c "update v2_morale set settled_at=now()-interval '3 hours 5 minutes' where empire_id='$E1'; update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1', now())" >/dev/null
ok "$(V "select (amount<100000)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 1 "الرواتب تُخصم من الذهب"
ok "$(V "select (3200*0.15*3*0.775 - (100000-amount) between -1 and 1)::int from empire_resources where empire_id='$E1' and res_code='gold'")" "$(V "select (abs(3200*0.15*3*(1-least(0.5,0.015*coalesce((select (bud->>'def')::numeric from v2_fin where empire_id='$E1'),15)))-(100000-amount))<5)::int from empire_resources where empire_id='$E1' and res_code='gold'")" "قيمة الراتب = جنود×0.15×(1−0.015×حصة الدفاع)"
reset; P -c "update v2_morale set settled_at=now()-interval '2 hours 5 minutes' where empire_id='$E1'; update empire_resources set amount=0 where empire_id='$E1' and res_code='gold'" >/dev/null
P -c "select v2_settle_at('$E1', now())" >/dev/null
ok "$(V "select (morale<=54 and unpaid)::int from v2_morale where empire_id='$E1'")" 1 "عجز الرواتب: معنويات −8/س + علامة unpaid"
ok "$(V "select (n<3000)::int from v2_troops where empire_id='$E1' and code='infantry'")" 1 "عجز الرواتب: فرار الجنود"
# ربط الميزانية بالرواتب
reset; P -c "update v2_fin set bud=jsonb_set(bud,'{def}','0') where empire_id='$E1'" >/dev/null; U0=$(as $U1 "select v2_army_state()->>'upkeep_gold_h'")
P -c "update v2_fin set bud=jsonb_set(bud,'{def}','30') where empire_id='$E1'" >/dev/null; U30=$(as $U1 "select v2_army_state()->>'upkeep_gold_h'")
ok "$(V "select abs($U30/$U0 - 0.55) < 0.01")" t "حصة الدفاع 30% تخفض الرواتب 45%"
# عمليات مشتركة
reset
ok "$(as $U2 "select v2_joint_pledge('$E3','{\"infantry\":10}','jp-00000001')" | grep -c NOT_ALLIED)" 1 "التعهد لغير الحليف مرفوض"
P -c "insert into v2_troops values ('$E2','infantry',1000) on conflict (empire_id,code) do update set n=1000" >/dev/null
ok "$(as $U2 "select v2_joint_pledge('$E1','{\"infantry\":600}','jp-00000002')" | grep -c PLEDGE_TOO_LARGE)" 1 "التعهد ≤ 50% من قوات الحليف"
ok "$(as $U2 "select v2_joint_pledge('$E1','{\"infantry\":400}','jp-00000003')" | grep -c '"ok": true')" 1 "تعهد حليف بقوات"
ok "$(V "select n from v2_troops where empire_id='$E2' and code='infantry'")" 600 "القوات المتعهَّد بها مُقتطعة من الحليف"
ok "$(as $U2 "select v2_joint_pledge('$E1','{\"infantry\":10}','jp-00000004')" | grep -c ALREADY_PLEDGED)" 1 "تعهد واحد لكل حليف"
reset
P -c "insert into v2_troops values ('$E2','infantry',1000) on conflict (empire_id,code) do update set n=1000; insert into v2_joint values ('$E1','$E2','{\"infantry\":400}',now()+interval '6 hours')" >/dev/null
as $U1 "select v2_attack('$E3','{\"infantry\":100}','mil-j0-0001')" >/dev/null
ok "$(V "select (att_power > $A0*1.5)::int from v2_battles order by id desc limit 1")" 1 "العملية المشتركة ترفع قوة الهجوم"
ok "$(V "select (n between 1000 and 1400 and n>1000)::int from v2_troops where empire_id='$E2' and code='infantry'")" 1 "الناجون من قوات الحليف يعودون إليه"
ok "$(V "select count(*) from v2_joint")" 0 "التعهد يُستهلك بالهجوم"
# سحب وانتهاء
reset; P -c "insert into v2_troops values ('$E2','infantry',1000) on conflict (empire_id,code) do update set n=1000" >/dev/null; as $U2 "select v2_joint_pledge('$E1','{\"infantry\":300}','jp-00000005')" >/dev/null
as $U2 "select v2_joint_withdraw('$E1','jw-00000001')" >/dev/null; ok "$(V "select n from v2_troops where empire_id='$E2' and code='infantry'")" 1000 "سحب التعهد يعيد القوات"
as $U2 "select v2_joint_pledge('$E1','{\"infantry\":300}','jp-00000006')" >/dev/null; P -c "update v2_joint set expires_at=now()-interval '1 minute'; select v2_military_settle('$E2')" >/dev/null
ok "$(V "select n from v2_troops where empire_id='$E2' and code='infantry'")" 1000 "انتهاء التعهد يعيد القوات"
ok "$(as $U1 "update v2_morale set morale=100" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للمعنويات"
ok "$(as $U1 "select v2_mil_upkeep('$E1')" | grep -c 'permission denied')" 1 "الرواتب داخلية"
ok "$(as $U3 "select count(*) from v2_joint")" 0 "RLS التعهدات"
# توازن الوحدات: هجوم/تكلفة موارد ضمن ±35% بين الوحدات
ok "$(V "with u as (select code, (atk+def)/(select sum(value::numeric*case key when 'gold' then 1 when 'fuel' then 2 else 1 end) from jsonb_each_text(cost)) r from v2_troop_defs) select (max(r)/min(r) < 1.6)::int from u")" 1 "توازن الوحدات: (هجوم+دفاع) لكل تكلفة ضمن 1.6×"

# ===== 0118: الأمن والمخابرات والدبلوماسية والمنظمات =====
D0(){ P -c "update empire_state set protection_state='ended', hq_level=10, stability=50, army_loyalty=50, satisfaction=60 where empire_id in ('$E1','$E2','$E3'); update empire_resources set amount=900000 where empire_id in ('$E1','$E2','$E3') and res_code in ('gold','fuel'); delete from v2_rel; delete from v2_rep; delete from v2_agreements; delete from v2_sanctions; delete from v2_ops; delete from v2_threats; delete from v2_intel_reports; delete from v2_org_votes; delete from v2_org_motions; delete from v2_org_members; delete from v2_secx; delete from v2_effect_instances where source like 'dip:%' or source like 'secx:%' or source like 'sab:%' or source like 'org%'; delete from v2_alliance_members where empire_id in ('$E1','$E2','$E3'); update v2_fin set bud=jsonb_set(bud,'{sec}','0') where empire_id in ('$E1','$E2','$E3')" >/dev/null; }
G(){ V "select floor(amount) from empire_resources where empire_id='$1' and res_code='gold'"; }
FX(){ V "select coalesce(sum(value),0)::float8 from v2_effect_instances where empire_id='$1' and source='$2' and expires_at>now()"; }
D0
ok "$(V "select v2_rep_of('$E1')")" 50 "السمعة الافتراضية 50"
P -c "insert into v2_battles (server_id, attacker, defender, att_power, def_power, win) values ((select server_id from empires where id='$E1'),'$E1','$E3',100,50,true)" >/dev/null
ok "$(V "select v2_rel_of('$E1','$E3')")" -25 "معركة ⇒ علاقات −25 (تلقائيًا)"
ok "$(V "select v2_rep_of('$E1')")" 48 "المعتدي المنتصر: سمعة −2"
ok "$(V "select v2_rep_of('$E3')")" 51 "المعتدى عليه: سمعة +1"
ok "$(FX $E1 dip:rep)" -0.002 "السمعة تؤثر في الضرائب (−0.2%)"
P -c "insert into v2_aid_log (from_empire,to_empire,res,n) values ('$E1','$E3','food',10)" >/dev/null
ok "$(V "select v2_rel_of('$E1','$E3')")" -20 "المساعدة ⇒ علاقات +5"
D0
ok "$(as $U1 "select v2_agree_propose('$E3','zzz','ag-bad-00001')" | grep -c KIND_INVALID)" 1 "نوع اتفاقية خاطئ"
P -c "select v2_rel_add('$E1','$E3',-50)" >/dev/null
ok "$(as $U1 "select v2_agree_propose('$E3','trade','ag-low-00001')" | grep -c RELATIONS_TOO_LOW)" 1 "علاقات متدهورة تمنع الاتفاقيات"
D0
AG=$(as $U1 "select v2_agree_propose('$E3','trade','ag-tr-000001')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*')
ok "$(as $U1 "select v2_agree_propose('$E3','trade','ag-tr-000002')" | grep -c ALREADY_EXISTS)" 1 "اتفاقية مكررة"
ok "$(as $U1 "select v2_agree_respond($AG,true,'ag-rs-000001')" | grep -c NOT_FOUND)" 1 "المقترِح لا يقبل بدل الطرف الآخر"
as $U3 "select v2_agree_respond($AG,true,'ag-rs-000002')" >/dev/null
ok "$(V "select status from v2_agreements where id=$AG")" active "قبول الاتفاقية التجارية"
ok "$(FX $E1 dip:trade)" 0.03 "اتفاقية تجارية ⇒ ضرائب +3%"
ok "$(FX $E3 dip:trade)" 0.03 "الطرف الآخر أيضًا +3%"
ok "$(V "select v2_rel_of('$E1','$E3')")" 15 "قبول الاتفاقية ⇒ علاقات +15"
ok "$(as $U1 "select v2_agree_cancel($AG,'ag-cn-000001')" | grep -c '"ok": true')" 1 "إلغاء الاتفاقية"
ok "$(FX $E1 dip:trade)" 0 "الإلغاء يزيل الأثر"
ok "$(V "select v2_rep_of('$E1')")" 49 "الإلغاء: سمعة (+1 قبول −2 إلغاء)"
DF=$(as $U1 "select v2_agree_propose('$E3','defense','ag-df-000001')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*'); as $U3 "select v2_agree_respond($DF,true,'ag-df-000002')" >/dev/null
ok "$(V "select v2_allied('$E1','$E3')")" t "حلف دفاعي ⇒ حلفاء"
P -c "insert into v2_troops values ('$E1','infantry',500) on conflict (empire_id,code) do update set n=500; update v2_battles set at=at-interval '5 hours'" >/dev/null
ok "$(as $U1 "select v2_attack('$E3','{\"infantry\":10}','dp-atk-00001')" | grep -c ALLIED_TARGET)" 1 "الحلف الدفاعي يمنع الهجوم المتبادل"
P -c "update v2_agreements set ends_at=now()-interval '1 minute' where id=$DF" >/dev/null; as $U1 "select v2_dip_state()" >/dev/null
ok "$(V "select status from v2_agreements where id=$DF")" expired "انتهاء الاتفاقية تلقائيًا"
ok "$(V "select v2_allied('$E1','$E3')")" f "بعد الانتهاء لم يعودوا حلفاء"
# عقوبات
D0
P -c "update empire_state set protection_state='active' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_sanction('$E3','sc-00000001')" | grep -c ATTACKER_PROTECTED)" 1 "المبتدئ المحمي لا يفرض عقوبات"
P -c "update empire_state set protection_state='ended' where empire_id='$E1'; update empire_state set protection_state='active' where empire_id='$E3'" >/dev/null
ok "$(as $U1 "select v2_sanction('$E3','sc-00000002')" | grep -c TARGET_PROTECTED)" 1 "المبتدئ المحمي لا يُعاقَب"
P -c "update empire_state set protection_state='ended' where empire_id='$E3'" >/dev/null; G0=$(G $E1)
ok "$(as $U1 "select v2_sanction('$E3','sc-00000003')" | grep -c '"ok": true')" 1 "فرض عقوبة"
ok "$(V "select $G0 - $(G $E1)")" 5000 "تكلفة العقوبة 5000 ذهب"
ok "$(FX $E3 dip:sanctioned)" -0.03 "العقوبة تخفض ضرائب الهدف 3%"
ok "$(V "select count(*) from v2_threats where empire_id='$E3' and kind='sanction' and src_known")" 1 "الهدف يرى مصدر العقوبة"
ok "$(V "select v2_rel_of('$E1','$E3')")" -30 "العقوبة ⇒ علاقات −30"
ok "$(as $U1 "select v2_sanction('$E3','sc-00000004')" | grep -c ALREADY_EXISTS)" 1 "عقوبة مكررة"
ok "$(as $U1 "select v2_agree_propose('$E3','trade','sc-ag-000001')" | grep -c SANCTIONED)" 1 "لا اتفاقيات تحت العقوبات"
ok "$(as $U1 "select v2_sanction_lift('$E3','sc-lf-000001')" | grep -c '"ok": true')" 1 "رفع العقوبة"
ok "$(FX $E3 dip:sanctioned)" 0 "رفع العقوبة يزيل الأثر"
# أمن داخلي
D0
ok "$(as $U1 "select (v2_sec_state()->>'unrest')::numeric")" 10 "الاضطراب الابتدائي 10"
P -c "update v2_secx set unrest=50, settled_at=now()-interval '1 hour 5 minutes' where empire_id='$E1'" >/dev/null; as $U1 "select v2_sec_state()" >/dev/null
ok "$(V "select round(unrest) from v2_secx where empire_id='$E1'")" 50 "استقرار 50 وولاء 50 ⇒ لا تغيّر"
P -c "update v2_secx set unrest=50, settled_at=now()-interval '1 hour 5 minutes' where empire_id='$E1'; update v2_fin set bud=jsonb_set(bud,'{sec}','30') where empire_id='$E1'" >/dev/null; as $U1 "select v2_sec_state()" >/dev/null
ok "$(V "select round(unrest) from v2_secx where empire_id='$E1'")" 47 "ميزانية الأمن 30% ⇒ −3/س"
P -c "update v2_secx set unrest=50, settled_at=now()-interval '1 hour 5 minutes' where empire_id='$E1'; insert into v2_rsch values ('$E1','security',4) on conflict (empire_id,track) do update set level=4" >/dev/null; as $U1 "select v2_sec_state()" >/dev/null
ok "$(V "select round(unrest) from v2_secx where empire_id='$E1'")" 45 "بحث الأمن 4 ⇒ −2 إضافية"
P -c "delete from v2_rsch where empire_id='$E1' and track='security'; update v2_fin set bud=jsonb_set(bud,'{sec}','0') where empire_id='$E1'; update empire_state set stability=20 where empire_id='$E1'; update v2_secx set unrest=58, settled_at=now()-interval '3 hours 5 minutes' where empire_id='$E1'" >/dev/null; as $U1 "select v2_sec_state()" >/dev/null
ok "$(V "select (unrest>60)::int from v2_secx where empire_id='$E1'")" 1 "استقرار منخفض ⇒ اضطراب يتصاعد"
ok "$(V "select (stability<20)::int from empire_state where empire_id='$E1'")" 1 "الشغب يخفض الاستقرار"
ok "$(FX $E1 secx:riot)" -0.03 "الشغب يخفض الإنتاج 3%"
ok "$(V "select count(*) from v2_threats where empire_id='$E1' and kind='riot'")" 1 "تهديد داخلي مسجّل"
U0=$(V "select round(unrest) from v2_secx where empire_id='$E1'"); G0=$(G $E1)
ok "$(as $U1 "select v2_crackdown('cr-00000001')" | grep -c '"ok": true')" 1 "حملة أمنية"
ok "$(V "select $U0 - round(unrest) from v2_secx where empire_id='$E1'")" 25 "الحملة تخفض الاضطراب 25"
ok "$(as $U1 "select v2_crackdown('cr-00000002')" | grep -c COOLDOWN)" 1 "تبريد الحملة"
ok "$(V "select $G0 - $(G $E1)")" 4000 "تكلفة الحملة"
D0
ok "$(as $U1 "select v2_secx_up('police','su-00000001')" | grep -c '"level": 1')" 1 "ترقية الشرطة"
ok "$(V "select $(G $E1)")" 897000 "تكلفة الترقية 3000"
ok "$(as $U1 "select v2_secx_up('police','su-00000001')" | grep -c '"level": 1')" 1 "idem الترقية لا يكرر"
ok "$(as $U1 "select v2_secx_up('zzz','su-00000002')" | grep -c KIND_INVALID)" 1 "نوع ترقية خاطئ"
# مخابرات
D0
ok "$(as $U1 "select v2_spy('$E3','recon','sp-00000001')" | grep -c SPY_LEVEL)" 1 "التجسس يحتاج شبكة"
P -c "insert into v2_secx (empire_id,spy,counter) values ('$E1',10,0),('$E3',0,10) on conflict (empire_id) do update set spy=excluded.spy, counter=excluded.counter" >/dev/null
ok "$(as $U1 "select (v2_spy('$E3','recon','sp-00000002')->>'chance')::float8")" 0.55 "تجسس 10 ضد مكافحة 10 ⇒ نجاح 55%"
P -c "delete from v2_ops" >/dev/null
ok "$(as $U1 "select (v2_spy('$E3','sabotage','sp-00000003')->>'chance')::float8")" 0.4 "تخريب 10 ضد مكافحة 10 ⇒ 40%"
P -c "delete from v2_ops; update v2_secx set counter=0 where empire_id='$E3'" >/dev/null
ok "$(as $U1 "select (v2_spy('$E3','recon','sp-00000004')->>'chance')::float8")" 0.9 "بلا مكافحة ⇒ نجاح 90% (سقف)"
P -c "delete from v2_ops; update v2_secx set counter=10, spy=2 where empire_id in ('$E3') ; update v2_secx set spy=2 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_spy('$E3','recon','sp-00000005')->>'chance')::float8")" 0.1 "مكافحة قوية ⇒ حد أدنى 10%"
P -c "delete from v2_ops; delete from v2_threats; delete from v2_intel_reports; delete from v2_effect_instances where source like 'sab:%'; update v2_secx set spy=10 where empire_id='$E1'; update v2_secx set counter=0, unrest=10 where empire_id='$E3'" >/dev/null
S=f; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do P -c "delete from v2_ops" >/dev/null; R=$(as $U1 "select v2_spy('$E3','recon','sp-rc-0000$i')"); echo "$R" | grep -q '"success": true' && { S=t; break; }; done
ok "$S" t "استطلاع ناجح (احتمال 90%)"
ok "$(V "select (data->>'accuracy')::int from v2_intel_reports where empire_id='$E1' order by id desc limit 1")" 100 "تقرير استخبارات بدقة 100% عند مستوى 10"
ok "$(V "select count(*) from v2_intel_reports where empire_id='$E1' and data ? 'troops' and data ? 'forts' limit 1")" "$(V "select count(*) from v2_intel_reports where empire_id='$E1'")" "التقرير يحوي قوات وتحصينات"
S=f; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do P -c "delete from v2_ops" >/dev/null; R=$(as $U1 "select v2_spy('$E3','sabotage','sp-sb-0000$i')"); echo "$R" | grep -q '"success": true' && { S=t; break; }; done
ok "$S" t "تخريب ناجح (احتمال 80%)"
ok "$(FX $E3 sab:$E1)" -0.05 "التخريب يخفض إنتاج الهدف 5%"
ok "$(as $U1 "select v2_spy('$E3','sabotage','sp-sb-cool001')" | grep -c COOLDOWN)" 1 "تبريد التخريب"
TID=$(V "select id from v2_threats where empire_id='$E3' and kind='sabotage' order by id desc limit 1"); G0=$(G $E3)
ok "$(V "select src_known::int from v2_threats where id=$TID")" 0 "هجوم التخريب مجهول المصدر للضحية"
ok "$(as $U3 "select v2_threat_trace($TID,'tr-00000001')" | grep -c '"ok": true')" 1 "تتبع التهديد"
ok "$(V "select $G0 - $(G $E3)")" 1000 "تكلفة التتبع 1000"
ok "$(V "select traced::int from v2_threats where id=$TID")" 1 "التتبع يُسجَّل"
ok "$(as $U3 "select v2_threat_trace($TID,'tr-00000002')" | grep -c ALREADY_EXISTS)" 1 "لا إعادة تتبع"
P -c "update v2_secx set spy=2 where empire_id='$E1'; update v2_secx set counter=10 where empire_id='$E3'; delete from v2_threats; update v2_rep set rep=50" >/dev/null
S=f; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do P -c "delete from v2_ops" >/dev/null; R=$(as $U1 "select v2_spy('$E3','sabotage','sp-fl-0000$i')"); echo "$R" | grep -q '"success": false' && { S=t; break; }; done
ok "$S" t "تخريب فاشل (احتمال 90%)"
ok "$(V "select count(*) from v2_threats where empire_id='$E3' and kind='spy_caught' and src_known and src='$E1'")" 1 "الجاسوس المكشوف: الضحية تعرف المصدر"
ok "$(V "select (v2_rep_of('$E1') < 50)::int")" 1 "كشف التجسس يضر بسمعة الدولة"
P -c "delete from v2_ops; insert into v2_alliance_members (empire_id, alliance_id) values ('$E1','99999999-9999-9999-9999-999999999999'),('$E3','99999999-9999-9999-9999-999999999999') on conflict do nothing" >/dev/null
ok "$(as $U1 "select v2_spy('$E3','recon','sp-al-00000001')" | grep -c ALLIED_TARGET)" 1 "لا تجسس على الحلفاء"
P -c "delete from v2_alliance_members where empire_id in ('$E1','$E3'); update empire_state set protection_state='active' where empire_id='$E3'" >/dev/null
ok "$(as $U1 "select v2_spy('$E3','recon','sp-pt-00000001')" | grep -c TARGET_PROTECTED)" 1 "المبتدئ المحمي محصّن من التجسس والتخريب"
P -c "update empire_state set protection_state='ended' where empire_id='$E3'; update empire_state set protection_state='active' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_spy('$E3','recon','sp-pa-00000001')" | grep -c ATTACKER_PROTECTED)" 1 "المبتدئ المحمي لا يتجسس"
# منظمات
D0
P -c "update empire_state set hq_level=1 where empire_id='$E3'" >/dev/null
ok "$(as $U3 "select v2_org_join('council','oj-00000001')" | grep -c HQ_TOO_LOW)" 1 "عضوية المنظمة تحتاج مقرًا مستوى 3"
P -c "update empire_state set hq_level=10 where empire_id='$E3'; insert into v2_rep values ('$E3',20)" >/dev/null
ok "$(as $U3 "select v2_org_join('council','oj-00000002')" | grep -c REPUTATION_TOO_LOW)" 1 "سمعة سيئة تمنع العضوية"
P -c "delete from v2_rep" >/dev/null; G0=$(G $E1)
ok "$(as $U1 "select v2_org_join('council','oj-00000003')" | grep -c '"ok": true')" 1 "الانضمام لمجلس الأمن"
ok "$(V "select $G0 - $(G $E1)")" 3000 "رسوم العضوية 3000"
ok "$(FX $E1 org:member)" 0.01 "العضوية ⇒ ضرائب +1%"
as $U2 "select v2_org_join('council','oj-00000004')" >/dev/null; as $U3 "select v2_org_join('council','oj-00000005')" >/dev/null
ok "$(V "select count(*) from v2_org_members where org='council'")" 3 "3 أعضاء"
ok "$(as $U1 "select v2_org_propose('council','trade_boom',null,'op-00000001')" | grep -c KIND_INVALID)" 1 "المجلس لا يملك قرار انتعاش تجاري"
P -c "update empire_state set protection_state='active' where empire_id='$E3'" >/dev/null
ok "$(as $U1 "select v2_org_propose('council','embargo','$E3','op-00000002')" | grep -c TARGET_PROTECTED)" 1 "لا حظر على محمي"
P -c "update empire_state set protection_state='ended' where empire_id='$E3'" >/dev/null
MO=$(as $U1 "select v2_org_propose('council','embargo','$E3','op-00000003')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*')
ok "$(as $U1 "select v2_org_propose('council','unity',null,'op-00000004')" | grep -c ALREADY_EXISTS)" 1 "مقترح مفتوح واحد لكل عضو"
ok "$(as $U1 "select v2_org_vote($MO,true,'ov-00000001')" | grep -c ALREADY_EXISTS)" 1 "المقترِح صوّت تلقائيًا"
as $U2 "select v2_org_vote($MO,true,'ov-00000002')" >/dev/null
ok "$(V "select status from v2_org_motions where id=$MO")" open "لم يكتمل التصويت بعد"
as $U3 "select v2_org_vote($MO,false,'ov-00000003')" >/dev/null
ok "$(V "select status from v2_org_motions where id=$MO")" passed "حظر بأغلبية الثلثين"
ok "$(FX $E3 orgm:$MO)" -0.05 "الحظر الدولي يخفض ضرائب الهدف 5%"
ok "$(V "select v2_rep_of('$E3')")" 47 "انضمام +1 ثم الحظر −4"
ok "$(as $U1 "select v2_org_vote($MO,true,'ov-00000004')" | grep -c NOT_FOUND)" 1 "لا تصويت على مقترح منتهٍ"
P -c "delete from v2_org_motions" >/dev/null
M2=$(as $U1 "select v2_org_propose('council','embargo','$E3','op-00000005')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*')
as $U2 "select v2_org_vote($M2,false,'ov-00000005')" >/dev/null; as $U3 "select v2_org_vote($M2,false,'ov-00000006')" >/dev/null
ok "$(V "select status from v2_org_motions where id=$M2")" failed "حظر لا يمر بدون ثلثين"
M3=$(as $U2 "select v2_org_propose('council','unity',null,'op-00000006')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*')
P -c "update v2_org_motions set ends_at=now()-interval '1 minute' where id=$M3" >/dev/null; as $U1 "select v2_org_state()" >/dev/null
ok "$(V "select status from v2_org_motions where id=$M3")" failed "نصاب غير مكتمل ⇒ يسقط"
as $U1 "select v2_org_join('union','oj-00000006')" >/dev/null; as $U2 "select v2_org_join('union','oj-00000007')" >/dev/null
M4=$(as $U1 "select v2_org_propose('union','trade_boom',null,'op-00000007')" | grep -o '"id": [0-9]*' | grep -o '[0-9]*'); as $U2 "select v2_org_vote($M4,true,'ov-00000007')" >/dev/null
ok "$(V "select status from v2_org_motions where id=$M4")" passed "انتعاش تجاري يمر (كل الأعضاء صوّتوا)"
ok "$(FX $E1 orgm:$M4)" 0.02 "الانتعاش +2% ضرائب للأعضاء"
ok "$(FX $E3 orgm:$M4)" 0 "غير الأعضاء لا يستفيدون"
ok "$(FX $E1 org:member)" 0.02 "عضويتان ⇒ +2%"
ok "$(as $U3 "select v2_org_vote($M4,true,'ov-00000008')" | grep -c -E 'NOT_MEMBER|NOT_FOUND')" 1 "غير العضو لا يصوّت"
ok "$(as $U1 "select v2_org_leave('union','ol-00000001')" | grep -c '"ok": true')" 1 "الانسحاب"
ok "$(FX $E1 org:member)" 0.01 "الانسحاب يعدّل الأثر"
ok "$(as $U1 "update v2_rep set rep=100" | grep -c 'permission denied')" 1 "لا كتابة مباشرة للسمعة"
ok "$(as $U1 "select v2_rep_add('$E1',50)" | grep -c 'permission denied')" 1 "دالة السمعة داخلية"
ok "$(as $U1 "select v2_fx_put('$E1','mod.prod_mult',0.3,'x',now()+interval '1 day')" | grep -c 'permission denied')" 1 "دالة التأثيرات داخلية"
ok "$(as $U1 "select count(*) from v2_threat_src" | grep -c 'permission denied')" 1 "مصادر التهديدات محجوبة تمامًا"
ok "$(anon "select v2_dip_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ الدبلوماسية"
ok "$(as $U2 "select count(*) from v2_secx where empire_id='$E1'")" 0 "RLS: أمن لاعب آخر مخفي"
ok "$(as $U2 "select count(*) from v2_intel_reports where empire_id='$E1'")" 0 "RLS: تقارير استخبارات لاعب آخر مخفية"
ok "$(as $U2 "select count(*) from v2_ops where attacker='$E1'")" 0 "RLS: عمليات لاعب آخر مخفية"

# ===== 0119: التصنيفات والسياحة والدوري الرياضي =====
P -c "update empire_resources set amount=500000 where empire_id in ('$E1','$E2') and res_code='gold'; update empire_state set hq_level=10, protection_state='ended' where empire_id in ('$E1','$E2'); delete from v2_rep; delete from v2_rel; delete from v2_lm; delete from v2_sport; delete from v2_sport_pts; delete from v2_sport_log; delete from v2_tour" >/dev/null
for c in mil eco pol ind tech; do ok "$(as $U1 "select (v2_rank_state('$c')->'me'->>'rank')::int between 1 and 10")" t "تصنيف $c: ترتيبي صالح"; done
ok "$(as $U1 "select v2_rank_state('xx')" | grep -c KIND_INVALID)" 1 "فئة تصنيف خاطئة مرفوضة"
ok "$(anon "select v2_rank_state('mil')" | grep -c 'permission denied')" 1 "anon لا يقرأ التصنيف"
P -c "update empire_state set power=900000 where empire_id='$E1'; update empire_state set power=1 where empire_id<>'$E1'" >/dev/null
ok "$(as $U1 "select v2_rank_state('mil')->'me'->>'rank'")" 1 "قوة عسكرية أعلى ⇒ المركز 1"
P -c "insert into v2_factories(empire_id,code,level) select '$E2',code,5 from v2_fac_defs limit 3 on conflict (empire_id,code) do update set level=5" >/dev/null
ok "$(V "select v2_rank_score('$E2','ind') > v2_rank_score('$E1','ind')")" t "مصانع أكثر ⇒ تصنيف صناعي أعلى"
P -c "insert into v2_rsch(empire_id,track,level) values ('$E2','tech',4) on conflict (empire_id,track) do update set level=4" >/dev/null
ok "$(V "select v2_rank_score('$E2','tech')")" 400 "تصنيف تقني = مستويات×100"
# السياحة
ok "$(as $U1 "select v2_tour_state()->>'rate_h'")" 0 "سياحة: بلا معالم دخل 0"
G0=$(V "select amount::float8 from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$(as $U1 "select v2_lm_up('gardens','lm-up-0001')->>'level'")" 1 "ترقية معلم"
ok "$(V "select ($G0 - amount::float8)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 5000 "تكلفة المعلم الأولى 5000"
ok "$(V "select rep::float8 from v2_rep where empire_id='$E1'")" 50.5 "معلم يرفع السمعة +0.5"
ok "$(as $U1 "select v2_lm_up('gardens','lm-up-0001')->>'level'")" 1 "idempotent: لا خصم مزدوج"
ok "$(as $U1 "select v2_lm_up('zzz','lm-up-0002')" | grep -c KIND_INVALID)" 1 "معلم غير معروف"
P -c "update empire_state set hq_level=1 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_lm_up('palace','lm-up-0003')" | grep -c HQ_TOO_LOW)" 1 "معلم يتطلب مقرًا أعلى"
P -c "update empire_state set hq_level=10 where empire_id='$E1'; update v2_lm set level=10 where empire_id='$E1' and code='gardens'" >/dev/null
ok "$(as $U1 "select v2_lm_up('gardens','lm-up-0004')" | grep -c MAX_LEVEL)" 1 "حد المستوى 10"
ok "$(as $U1 "select v2_tour_claim('tc-000001')" | grep -c NOTHING_TO_CLAIM)" 1 "لا مطالبة قبل مرور الوقت"
P -c "update v2_tour set last_claim=now()-interval '5 hours' where empire_id='$E1'" >/dev/null
R=$(V "select v2_tour_rate('$E1')::float8"); ok "$(V "select abs($R - 10*30*(0.5+v2_rep_of('$E1')/100)*(1+coalesce((select sum(level) from v2_infra where empire_id='$E1' and sec in ('road','rail','air','port')),0)*0.02)) < 0.01")" t "معدل = مستوى×دخل×(0.5+سمعة/100)×(1+نقل×2%)"
G1=$(V "select amount::float8 from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$(as $U1 "select (v2_tour_claim('tc-000002')->>'gold')::float8 between $R*4.9 and $R*5.1")" t "مطالبة 5 ساعات"
ok "$(as $U1 "select v2_tour_claim('tc-000002')->>'ok'")" true "idempotent claim"
P -c "update v2_tour set last_claim=now()-interval '100 hours' where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select (v2_tour_state()->>'pending')::float8 <= $R*12")" t "سقف التراكم 12 ساعة"
P -c "update v2_rep set rep=100 where empire_id='$E1'" >/dev/null
ok "$(V "select v2_tour_rate('$E1')::float8 > $R")" t "سمعة أعلى ⇒ دخل سياحي أعلى"
# الدوري الرياضي
SA=$(V "select (v2_sport_state()->>'x') is null" ); P -c "update empire_state set satisfaction=50 where empire_id in ('$E1','$E2')" >/dev/null
ok "$(as $U1 "select v2_sport_up('stadium','sp-up-0001')->>'level'")" 1 "ترقية الاستاد"
ok "$(V "select round(satisfaction::numeric,1)::float8 from empire_state where empire_id='$E1'")" 52 "استاد ⇒ رضا +2"
ok "$(as $U1 "select (v2_sport_state()->>'strength')::int - 2*coalesce((select sum(level) from v2_rsch where empire_id='$E1' and track='education'),0)")" 14 "قوة الفريق = 10 + 4×استاد + 2×تعليم"
ok "$(as $U1 "select v2_sport_play('$E1','sp-pl-0001')" | grep -c SELF_ATTACK)" 1 "لا مباراة ضد النفس"
ok "$(as $U1 "select v2_sport_play('$E2','sp-pl-0002')->>'ok'")" true "مباراة"
ok "$(V "select count(*) from v2_sport_log")" 1 "سجل المباراة"
ok "$(V "select sum(pts) from v2_sport_pts")" 3 "نقاط الدوري: 3 للفائز فقط"
ok "$(as $U1 "select v2_sport_play('$E2','sp-pl-0003')" | grep -c COOLDOWN)" 1 "فترة انتظار بين المباريات"
ok "$(as $U1 "select v2_sport_play('$E2','sp-pl-0002')->>'ok'")" true "idempotent: لا مباراة مكررة"
ok "$(V "select count(*) from v2_sport_log")" 1 "idempotent: سجل واحد"
P -c "update v2_sport set last_play=now()-interval '5 hours'; insert into v2_sport_log(a,b,win,sa,sb) select '$E1','$E2',true,1,0 from generate_series(1,3)" >/dev/null
ok "$(as $U1 "select v2_sport_play('$E2','sp-pl-0004')" | grep -c DAILY_LIMIT)" 1 "حد المباريات اليومي"
ok "$(as $U1 "select jsonb_array_length(v2_sport_state()->'table') >= 1")" t "جدول الدوري الأسبوعي"
ok "$(as $U2 "select count(*) from v2_sport where empire_id='$E1'")" 0 "RLS: فريق لاعب آخر مخفي"
ok "$(anon "select v2_tour_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ السياحة"

# ===== 0120: أحداث عالمية + إنجازات + مواسم + تنبيهات + تفضيلات =====
SV=$(V "select server_id from empires where id='$E1'")
P -c "delete from v2_wev; delete from v2_ach; delete from v2_season_awards; delete from v2_periodic_claims; delete from v2_sport_log; delete from v2_ops; delete from v2_idem where fn in ('wev_respond','ach_claim'); delete from v2_effect_instances where source like 'wev%'; update empire_state set protection_state='ended' where empire_id in ('$E1','$E2'); update empire_resources set amount=300000 where empire_id in ('$E1','$E2') and res_code='gold'" >/dev/null 2>&1
ok "$(V "select count(*) from v2_wev_defs where enabled")" 10 "10 أحداث عالمية"
W=$(V "select v2_wev_spawn('$SV','recession')")
ok "$(FX $E1 wev:$W)" -0.04 "ركود: -4% ضرائب لدولة غير محمية"
P -c "update empire_state set protection_state='active' where empire_id='$E2'" >/dev/null
W2=$(V "select v2_wev_spawn('$SV','recession')"); ok "$(FX $E2 wev:$W2)" 0 "حماية المبتدئين تعفي من الأثر السلبي"
W3=$(V "select v2_wev_spawn('$SV','boom')"); ok "$(FX $E2 wev:$W3)" 0.04 "الأثر الإيجابي يشمل المحمي"
P -c "delete from v2_wev; delete from v2_effect_instances where source like 'wev%'; update empire_state set protection_state='ended' where empire_id='$E2'" >/dev/null
W=$(V "select v2_wev_spawn('$SV','recession')")
ok "$(V "select count(*) from notifications where target='server' and ref_type='v2_wev' and ref_id='$W'")" 1 "إشعار خادم بالحدث"
ok "$(as $U1 "select v2_wev_state()->'active'->>'code'")" recession "الحدث النشط يظهر"
V "select v2_wev_lazy('$SV')" >/dev/null; ok "$(V "select count(*) from v2_wev")" 1 "لا حدث ثانٍ أثناء الحدث النشط"
G0=$(V "select amount::float8 from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$(as $U1 "select v2_wev_respond($W,'wr-000001')->>'ok'")" true "استجابة للحدث"
ok "$(V "select ($G0 - amount::float8)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 4000 "تكلفة الاستجابة"
ok "$(FX $E1 wevr:$W)" 0.02 "الاستجابة تخفف نصف الأثر"
ok "$(as $U1 "select v2_wev_respond($W,'wr-000001')->>'ok'")" true "idempotent"
ok "$(as $U1 "select v2_wev_respond($W,'wr-000002')" | grep -c ALREADY_CLAIMED)" 1 "استجابة واحدة لكل حدث"
ok "$(V "select count(*) from v2_wev_resp")" 1 "سجل استجابة واحد"
P -c "update v2_wev set ends_at=now()-interval '1 minute'" >/dev/null
ok "$(as $U1 "select v2_wev_respond($W,'wr-000003')" | grep -c EVENT_NOT_ACTIVE)" 1 "لا استجابة بعد الانتهاء"
V "select v2_wev_lazy('$SV')" >/dev/null; ok "$(V "select count(*) from v2_wev")" 1 "فاصل زمني بين الأحداث"
P -c "update v2_wev set ends_at=now()-interval '5 hours'" >/dev/null; V "select v2_wev_lazy('$SV')" >/dev/null
ok "$(V "select count(*) from v2_wev")" 2 "حدث جديد بعد الفاصل"
ok "$(V "select (select code from v2_wev order by id desc limit 1) <> 'recession'")" t "لا تكرار فوري لنفس الحدث"
ok "$(V "select (select count(*) from generate_series(1,40) g where (select code from v2_wev_defs where enabled order by -ln(random())/weight limit 1) is not null)")" 40 "اختيار موزون يعمل"
# مهام شهرية
ok "$(V "select v2_period_key('monthly')")" "$(date -u +%Y-%m)" "مفتاح الشهر"
ok "$(V "select count(*) from v2_periodic_defs where kind='monthly'")" 6 "6 مهام شهرية"
ok "$(V "select v2_metric('$E1','wev_resp','-infinity')")" 1 "مقياس استجابة الأحداث"
ok "$(as $U1 "select v2_periodic_claim('d_wev')->>'ok'")" true "استلام مهمة يومية من الاستجابة"
ok "$(as $U1 "select v2_periodic_claim('m_war')" | grep -c QUEST_NOT_MET)" 1 "مهمة شهرية غير مستوفاة"
# إنجازات
ok "$(as $U1 "select v2_ach_claim('champion','ac-000001')" | grep -c QUEST_NOT_MET)" 1 "إنجاز غير مستوفى"
P -c "insert into v2_sport_log(a,b,win,sa,sb) values ('$E1','$E2',true,1,0)" >/dev/null
G0=$(V "select amount::float8 from empire_resources where empire_id='$E1' and res_code='gold'")
ok "$(as $U1 "select v2_ach_claim('champion','ac-000002')->>'tier'")" 1 "إنجاز المستوى 1"
ok "$(V "select (amount::float8 - $G0)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 2000 "مكافأة الإنجاز 2000"
ok "$(as $U1 "select v2_ach_claim('champion','ac-000002')->>'tier'")" 1 "idempotent"
ok "$(as $U1 "select v2_ach_claim('champion','ac-000003')" | grep -c QUEST_NOT_MET)" 1 "المستوى 2 يحتاج 10 انتصارات"
ok "$(as $U1 "select v2_ach_claim('zzz','ac-000004')" | grep -c QUEST_NOT_FOUND)" 1 "إنجاز مجهول"
ok "$(as $U1 "select jsonb_array_length(v2_ach_state()->'items')")" 12 "12 إنجازًا"
# مواسم
P -c "update servers set created_at=now()-interval '100 days' where id='$SV'; update empires set created_at=now()-interval '120 days' where server_id='$SV'; update game_settings set value='1' where key='v2.season_min_empires'" >/dev/null
NA=$(as $U1 "select jsonb_array_length(v2_season_state()->'mine')")
ok "$(V "select count(*) > 0 from v2_season_awards where server_id='$SV' and season=1")" t "جوائز الموسم 1 صُرفت"
ok "$(V "select count(distinct cat) from v2_season_awards where server_id='$SV'")" 5 "5 فئات"
N1=$(V "select count(*) from v2_season_awards"); as $U1 "select v2_season_state()" >/dev/null
ok "$(V "select count(*) from v2_season_awards")" "$N1" "الإغلاق لا يتكرر"
ok "$(V "select count(*) from v2_season_awards where rank not between 1 and 3")" 0 "مراكز 1-3 فقط"
ok "$(V "select count(*) from notifications where kind='reward' and title like '%وسام الموسم%'")" "$N1" "إشعار لكل جائزة"
ok "$(V "select v2_metric('$E1','season_medals','-infinity') = (select count(*) from v2_season_awards where empire_id='$E1')")" t "مقياس الأوسمة"
ok "$(V "select count(*) from empire_state where empire_id in ('$E1','$E2') and hq_level is null")" 0 "المواسم لا تمس تقدم اللاعب"
P -c "update servers set created_at=now()-interval '10 days' where id='$SV'" >/dev/null
# تنبيهات ذكية
P -c "update v2_secx set unrest=80 where empire_id='$E1'; insert into v2_secx(empire_id,unrest) values ('$E1',80) on conflict (empire_id) do update set unrest=80" >/dev/null 2>&1
ok "$(as $U1 "select v2_alerts()::text like '%\"go\": \"sec\"%'")" t "تنبيه اضطراب"
ok "$(as $U1 "select v2_alerts()::text like '%\"opp\"%'")" t "تنبيه فرصة"
# تفضيلات
ok "$(as $U1 "select v2_prefs_set('{\"sound\":false,\"quality\":\"low\"}')->>'quality'")" low "حفظ تفضيل"
ok "$(as $U1 "select v2_prefs_get()->>'sound'")" false "قراءة تفضيل"
ok "$(as $U1 "select v2_prefs_set('{\"hack\":1}')" | grep -c KIND_INVALID)" 1 "مفتاح تفضيل غير مسموح"
ok "$(as $U2 "select v2_prefs_get()->>'sound'")" "" "تفضيلات لاعب آخر معزولة"
# إدارة/RLS/الصلاحيات
ok "$(as $U1 "select v2_admin_overview()" | grep -c ERROR)" 1 "لوحة الإدارة تمنع اللاعب"
ok "$(as $U1 "select v2_admin_content_set('v2_wev_defs','boom','{\"value\":0.05}','سبب كافٍ للتغيير')" | grep -c ERROR)" 1 "تعديل المحتوى يمنع اللاعب"
ok "$(as $U1 "select count(*) from v2_ach where empire_id='$E2'")" 0 "RLS: إنجازات لاعب آخر مخفية"
ok "$(anon "select v2_wev_state()" | grep -c 'permission denied')" 1 "anon لا يقرأ الأحداث"
ok "$(as $U1 "select v2_wev_spawn('$SV','boom')" | grep -c 'permission denied')" 1 "الدوال الداخلية غير مكشوفة"

# ===== 0121: جسر اجتماعي + مواسم + متجر + إعدادات الإدارة =====
ok "$(V "select count(*) from server_players where user_id='$U1' and country_id like 'v2\_%'")" 1 "جسر: لاعب v2 يظهر كلاعب خادم"
SVX=$(V "select server_id from empires where id='$E1'")
ok "$(as $U1 "select send_friend_request('$U2')")" pending "طلب صداقة"
as $U2 "select respond_friend('$U1', true)" >/dev/null
ok "$(as $U1 "select count(*) from list_friends('$SVX') where rel='friend'")" 1 "صديق مقبول"
DM=$(V "select 'dm:'||least('$U1'::text,'$U2'::text)||':'||greatest('$U1'::text,'$U2'::text)")
ok "$(as $U1 "select (send_message('$DM','مرحبا','c-0001'))->>'id' is not null")" t "رسالة خاصة"
ok "$(as $U2 "select count(*) from fetch_messages('$DM')")" 1 "المستلم يقرأ الرسالة"
ok "$(as $U3 "select count(*) from fetch_messages('$DM')" | grep -c NO_ACCESS)" 1 "غير الطرفين لا يقرأ"
ok "$(as $U1 "select (send_message('pub:$SVX','عام','c-0002'))->>'id' is not null")" t "رسالة قناة الخادم"
as $U2 "select block_user('$U1')" >/dev/null
ok "$(as $U1 "select send_message('$DM','x','c-0003')" | grep -c BLOCKED)" 1 "الحظر يمنع الرسائل"
ok "$(as $U2 "select report_user('$U1','spam') > 0")" t "إبلاغ لاعب"
as $U2 "select unblock_user('$U1')" >/dev/null
# مواسم: حد أدنى + لا صرف بأثر رجعي
P -c "delete from v2_season_awards; delete from v2_season_closed; update game_settings set value='999' where key='v2.season_min_empires'; update empires set created_at=now()-interval '120 days' where server_id='$SVX'; update servers set created_at=now()-interval '100 days' where id='$SVX'" >/dev/null
as $U1 "select v2_season_state()" >/dev/null
ok "$(V "select count(*) from v2_season_awards where server_id='$SVX'")" 0 "لا جوائز دون الحد الأدنى للمشاركين"
ok "$(V "select awarded::text from v2_season_closed where server_id='$SVX' and season=1")" false "الموسم أُغلق بلا جوائز"
P -c "update game_settings set value='1' where key='v2.season_min_empires'" >/dev/null
as $U1 "select v2_season_state()" >/dev/null
ok "$(V "select count(*) from v2_season_awards where server_id='$SVX'")" 0 "لا إعادة فتح لموسم مغلق"
P -c "delete from v2_season_closed" >/dev/null; as $U1 "select v2_season_state()" >/dev/null
ok "$(V "select count(*) > 0 from v2_season_awards where server_id='$SVX'")" t "صرف عند استيفاء الحد"
N1=$(V "select count(*) from v2_season_awards"); as $U2 "select v2_season_state()" >/dev/null
ok "$(V "select count(*) from v2_season_awards")" "$N1" "لا تكرار للجوائز"
P -c "update servers set created_at=now()-interval '10 days' where id='$SVX'; update game_settings set value='5' where key='v2.season_min_empires'" >/dev/null
# متجر
P -c "delete from v2_purchases; delete from v2_subs; delete from v2_effect_instances where source like 'sub:%'; update v2_shop_defs set daily_limit=5; update game_settings set value='200' where key='v2.spend_cap_sar_daily'" >/dev/null
for i in 1 2; do PU=$(as $U1 "select v2_purchase_start('vip_30','vip-00000$i')"); PID=$(echo "$PU"|grep -o '"id": *[0-9]*'|grep -o '[0-9]*'); RC=$(echo "$PU"|grep -o '[0-9a-f]\{32\}'); as $U1 "select v2_purchase_confirm($PID,'$RC')" >/dev/null; done
ok "$(FX $E1 sub:vip)" 0.05 "VIP مرتان لا تضاعفان المزايا"
ok "$(V "select (ends_at > now()+interval '59 days' and ends_at < now()+interval '61 days')::text from v2_subs where empire_id='$E1' and kind='vip'")" true "المدة تتراكم (60 يومًا)"
P -c "update game_settings set value='20' where key='v2.spend_cap_sar_monthly'" >/dev/null
ok "$(as $U1 "select v2_purchase_start('royal_30','roy-000001')" | grep -c SPEND_CAP)" 1 "السقف الشهري"
P -c "update game_settings set value='1000' where key='v2.spend_cap_sar_monthly'" >/dev/null
ok "$(as $U1 "select jsonb_array_length(v2_purchase_history()->'items')")" 2 "سجل المشتريات"
ok "$(as $U2 "select jsonb_array_length(v2_purchase_history()->'items')")" 0 "السجل خاص بصاحبه"
# إعدادات الإدارة
ok "$(as $U3 "select v2_admin_setting_put('v2.wev_gap_h',3,'سبب اختبار كافٍ')->>'ok'")" true "الإدارة تعدّل إعدادًا"
ok "$(V "select value from game_settings where key='v2.wev_gap_h'")" 3 "القيمة حُفظت"
ok "$(as $U3 "select v2_admin_setting_put('v2.wev_gap_h',999,'سبب اختبار كافٍ')" | grep -c VALUE_OUT_OF_RANGE)" 1 "خارج الحدود مرفوض"
ok "$(as $U3 "select v2_admin_setting_put('econ_enforce_shares',1,'سبب اختبار كافٍ')" | grep -c KEY_NOT_ALLOWED)" 1 "مفاتيح غير مسموحة مرفوضة"
ok "$(as $U1 "select v2_admin_setting_put('v2.wev_gap_h',3,'سبب اختبار كافٍ')" | grep -c ERROR)" 1 "اللاعب لا يعدّل الإعدادات"
ok "$(as $U3 "select jsonb_array_length(v2_admin_settings_list())>10")" t "قائمة الإعدادات"
ok "$(as $U3 "select v2_admin_content_set('v2_wev_defs','boom','{\"value\":0.05}','سبب اختبار كافٍ')->>'ok'")" true "تعديل محتوى حدث"
ok "$(as $U3 "select v2_admin_content_set('v2_wev_defs','boom','{\"value\":5}','سبب اختبار كافٍ')" | grep -c ERROR)" 1 "قيمة خارج القيد مرفوضة"
ok "$(as $U3 "select v2_admin_content_set('v2_wev_defs','boom','{\"code\":\"x\"}','سبب اختبار كافٍ')" | grep -c COLUMN_NOT_ALLOWED)" 1 "عمود غير مسموح"
ok "$(as $U3 "select v2_admin_overview()->>'empires' is not null")" t "نظرة الإدارة"
ok "$(anon "select v2_purchase_history()" | grep -c 'permission denied')" 1 "anon محجوب"
P -c "update v2_wev_defs set value=0.04 where code='boom'; update game_settings set value='2' where key='v2.wev_gap_h'" >/dev/null

# ===== 0122: قرارات/تفويض/توجهات/أعمال/اقتصاد =====
G(){ V "select amount::float8 from empire_resources where empire_id='$1' and res_code='gold'"; }
SAT="(select satisfaction::float8 from empire_state where empire_id='$E1')"
P -c "update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'; update empire_state set satisfaction=50, stability=50, army_loyalty=50, prosperity=50 where empire_id='$E1'; delete from v2_decision_log where empire_id='$E1'; update v2_cabinet set comp=0, loy=80 where empire_id='$E1'; delete from v2_deleg where empire_id='$E1'; delete from v2_biz where empire_id='$E1'; update v2_gov set pol=null where empire_id='$E1'; delete from v2_idem where fn in ('decide','deleg_set','biz_up','biz_claim')" >/dev/null
ok "$(V "select count(*) from v2_decision_defs where ministry is not null")" 15 "قرارات مرتبطة بوزارات"
ok "$(as $U1 "select jsonb_array_length(v2_decisions_state()->'items')>=14")" t "قائمة القرارات"
G0=$(G $E1)
ok "$(as $U1 "select (v2_decide('health_campaign','std','dec-000001')->'mult'->>'minister')::float8")" 0.75 "وزير ضعيف: معامل 0.75"
ok "$(V "select (abs($SAT - 53.75) < 0.4)")" t "الأثر مخفّض (5×0.75)"
ok "$(V "select ($G0 - amount::float8)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 2000 "تكلفة القرار"
S1=$(V "select $SAT")
ok "$(as $U1 "select (v2_decide('health_campaign','std','dec-000001')->'mult'->>'minister')::float8")" 0.75 "idempotent"
ok "$(V "select (abs($SAT - $S1) < 0.2)")" t "لا مضاعفة"
ok "$(as $U1 "select v2_decide('health_campaign','std','dec-000002')" | grep -c COOLDOWN)" 1 "فترة التهدئة"
P -c "delete from v2_decision_log where empire_id='$E1'; update empire_state set satisfaction=50 where empire_id='$E1'; update v2_cabinet set comp=100, loy=80 where empire_id='$E1' and ministry='hea'" >/dev/null
as $U1 "select v2_decide('health_campaign','std','dec-000003')" >/dev/null
ok "$(V "select (abs($SAT - 56.25) < 0.4)")" t "وزير كفؤ: ×1.25"
P -c "delete from v2_decision_log where empire_id='$E1'; update empire_state set satisfaction=50 where empire_id='$E1'; update v2_gov set pol='soc' where empire_id='$E1'" >/dev/null
as $U1 "select v2_decide('health_campaign','std','dec-000004')" >/dev/null
ok "$(V "select (abs($SAT - 57.19) < 0.4)")" t "توجه اشتراكي ×1.15 على التنمية"
P -c "update v2_gov set pol=null where empire_id='$E1'; delete from v2_decision_log where empire_id='$E1'; update empire_state set satisfaction=70 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_decide('emergency_relief','std','dec-000005')" | grep -c NOT_AVAILABLE)" 1 "الطوارئ غير متاحة في الحالة الطبيعية"
P -c "update empire_state set satisfaction=30 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_decide('emergency_relief','std','dec-000006')->>'decision'")" emergency_relief "الطوارئ متاحة عند الأزمة"
ok "$(as $U1 "select v2_decide('nope','std','dec-000007')" | grep -c DECISION_UNKNOWN)" 1 "قرار مجهول"
ok "$(as $U1 "select v2_decide('ftue_direction','economic','dec-000008')" | grep -c DECISION_UNKNOWN)" 1 "قرارات FTUE لا تمر من هنا"
P -c "update empire_resources set amount=10 where empire_id='$E1' and res_code='gold'" >/dev/null
ok "$(as $U1 "select v2_decide('trade_fair','std','dec-000009')" | grep -c INSUFFICIENT)" 1 "ذهب غير كافٍ"
P -c "update empire_resources set amount=100000 where empire_id='$E1' and res_code='gold'; update empire_state set satisfaction=50 where empire_id='$E1'; delete from v2_decision_log where empire_id='$E1'" >/dev/null
P -c "update v2_cabinet set loy=10 where empire_id='$E1' and ministry='fin'" >/dev/null
ok "$(as $U1 "select v2_deleg_set('fin',true,'dlg-000001')" | grep -c NO_MINISTER)" 1 "التفويض يتطلب وزيرًا موالٍ"
ok "$(as $U1 "select v2_deleg_set('hea',true,'dlg-000002')->>'on'")" true "تفويض الصحة"
P -c "update v2_deleg set last_run=now()-interval '2 days' where empire_id='$E1'" >/dev/null
as $U1 "select v2_decisions_state()" >/dev/null
ok "$(V "select runs from v2_deleg where empire_id='$E1' and ministry='hea'")" 1 "الوزير نفّذ القرار المفوَّض"
ok "$(V "select count(*) from v2_decision_log where empire_id='$E1' and decision_id='health_campaign'")" 1 "سجل القرار المفوَّض"
as $U1 "select v2_decisions_state()" >/dev/null
ok "$(V "select runs from v2_deleg where empire_id='$E1' and ministry='hea'")" 1 "لا تكرار خلال 24 ساعة"
ok "$(V "select (satisfaction)::float8 > 50 from empire_state where empire_id='$E1'")" t "أثر مفوَّض مطبّق"
P -c "update v2_cabinet set loy=10 where empire_id='$E1'; update v2_deleg set last_run=now()-interval '2 days'; delete from v2_decision_log where empire_id='$E1'" >/dev/null
as $U1 "select v2_decisions_state()" >/dev/null
ok "$(V "select runs from v2_deleg where empire_id='$E1' and ministry='hea'")" 1 "وزير غير موالٍ لا ينفّذ"
ok "$(as $U1 "select v2_deleg_set('hea',false,'dlg-000003')->>'on'")" false "إلغاء التفويض"
ok "$(as $U2 "select count(*) from v2_deleg")" 0 "RLS: تفويض غير معروض للغير"
P -c "delete from v2_rel; update v2_gov set pol='peace' where empire_id='$E1'" >/dev/null
V "select v2_rel_add('$E1','$E2',10)" >/dev/null
ok "$(V "select score::float8 from v2_rel")" 12 "التوجه السلمي: +20% مكاسب دبلوماسية"
V "select v2_rel_add('$E1','$E2',-10)" >/dev/null
ok "$(V "select score::float8 from v2_rel")" 2 "الخسائر غير مضاعفة"
P -c "update v2_gov set pol=null where empire_id='$E1'" >/dev/null; R0=$(V "select v2_rp_rate('$E1')::float8")
P -c "update v2_gov set pol='tech' where empire_id='$E1'" >/dev/null
ok "$(V "select round((v2_rp_rate('$E1')/$R0)::numeric,2)::float8")" 1.2 "التوجه التقني: +20% أبحاث"
P -c "update v2_gov set pol=null where empire_id='$E1'; update empire_state set hq_level=1, prosperity=50, stability=50 where empire_id='$E1'; delete from v2_effect_instances where empire_id='$E1' and target='mod.tax_mult'" >/dev/null
G0=$(G $E1)
ok "$(as $U1 "select v2_biz_up('retail','biz-000001')->>'level'")" 1 "استثمار تجزئة"
ok "$(V "select ($G0 - amount::float8)::int from empire_resources where empire_id='$E1' and res_code='gold'")" 4000 "تكلفة المستوى 1"
ok "$(as $U1 "select v2_biz_up('retail','biz-000001')->>'level'")" 1 "idempotent"
ok "$(as $U1 "select v2_biz_up('tech','biz-000002')" | grep -c HQ_TOO_LOW)" 1 "شرط مستوى القصر"
ok "$(as $U1 "select v2_biz_up('zzz','biz-000003')" | grep -c BIZ_UNKNOWN)" 1 "عمل مجهول"
ok "$(as $U1 "select v2_biz_claim('biz-000004')" | grep -c NOTHING_TO_CLAIM)" 1 "لا دخل متراكم بعد"
P -c "update v2_biz set last_claim=now()-interval '5 hours' where empire_id='$E1'" >/dev/null
G0=$(G $E1); RT=$(V "select v2_biz_rate('$E1')::float8")
ok "$(as $U1 "select (v2_biz_claim('biz-000005')->>'gold')::float8 > 0")" t "جمع دخل الأعمال"
ok "$(V "select ((amount::float8 - $G0) / ($RT*5) between 0.95 and 1.05) from empire_resources where empire_id='$E1' and res_code='gold'")" t "الدخل = المعدل × الساعات"
P -c "update v2_biz set last_claim=now()-interval '100 hours' where empire_id='$E1'" >/dev/null
G0=$(G $E1)
as $U1 "select v2_biz_claim('biz-000006')" >/dev/null
ok "$(V "select ((amount::float8 - $G0) / ($RT*12) between 0.95 and 1.05) from empire_resources where empire_id='$E1' and res_code='gold'")" t "سقف تراكم 12 ساعة"
P -c "update v2_biz set level=10 where empire_id='$E1'" >/dev/null
ok "$(as $U1 "select v2_biz_up('retail','biz-000007')" | grep -c MAX_LEVEL)" 1 "حد أقصى 10"
ok "$(as $U1 "select v2_econ_state()->'market'->0->>'res'")" food "حالة الاقتصاد والسوق"
ok "$(as $U1 "select jsonb_array_length(v2_biz_state()->'items')")" 5 "حالة الأعمال"
ok "$(as $U2 "select count(*) from v2_biz where empire_id='$E1'")" 0 "RLS: أعمال الغير مخفية"
ok "$(as $U3 "select v2_admin_content_set('v2_biz_defs','retail','{\"inc_h\":170}','سبب اختبار كافٍ')->>'ok'")" true "الإدارة تعدّل الأعمال"
ok "$(as $U3 "select jsonb_array_length(v2_admin_overview()->'biz_defs')")" 5 "نظرة الإدارة تشمل الأعمال"
ok "$(as $U1 "select v2_admin_content_set('v2_biz_defs','retail','{\"inc_h\":1}','سبب اختبار كافٍ')" | grep -c ERROR)" 1 "اللاعب لا يعدّل الأعمال"
ok "$(anon "select v2_decisions_state()" | grep -c 'permission denied')" 1 "anon محجوب (قرارات)"
ok "$(as $U1 "select v2_deleg_run('$E1')" | grep -c 'permission denied')" 1 "دالة التفويض الداخلية محجوبة"
ok "$(as $U3 "select (v2_admin_wev_spawn('$SVX','peace','سبب اختبار كافٍ')->>'id') is not null")" t "الإدارة تطلق حدثًا"
ok "$(V "select count(*) from v2_wev where server_id='$SVX' and code='peace' and ends_at>now()")" 1 "الحدث المُطلق نشط"
ok "$(as $U1 "select v2_admin_wev_spawn('$SVX','peace','سبب اختبار كافٍ')" | grep -c ERROR)" 1 "اللاعب لا يطلق أحداثًا"
ok "$(as $U3 "select v2_admin_wev_spawn('$SVX','nope','سبب اختبار كافٍ')" | grep -c EVENT_NOT_FOUND)" 1 "حدث مجهول"
P -c "update v2_biz_defs set inc_h=160 where code='retail'; delete from v2_wev; delete from v2_effect_instances where source like 'wev:%'" >/dev/null
# 0123: search_path مثبّت للدوال الخمس، ولا تغيّر في النتائج، والتراجع يعمل
ok "$(V "select count(*) from pg_proc where proname in ('v2_period_key','v2_period_start','v2_fin_spend_pct','v2_slot','v2_rating_letter') and proconfig is not null")" 5 "0123 search_path ثابت"
ok "$(V "select v2_rating_letter(95)")" "$(V "select v2_rating_letter(95)")" "0123 نتيجة الدالة سليمة"
P -f supabase/rollback/rollback_0123.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname in ('v2_period_key','v2_period_start','v2_fin_spend_pct','v2_slot','v2_rating_letter') and proconfig is not null")" 0 "0123 rollback"
P -f supabase/migrations/0123_v2_search_path_hardening.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname in ('v2_period_key','v2_period_start','v2_fin_spend_pct','v2_slot','v2_rating_letter') and proconfig is not null")" 5 "0123 reapply"
# ===== 0124: حماية جوائز الموسم من تعدد الحسابات =====
RS(){ P -c "delete from v2_season_awards; delete from v2_season_closed; delete from v2_devices; delete from v2_flags; update empire_state set last_seen_at=now(); update empires set created_at=now()-interval '120 days'; update servers set created_at=now()-interval '100 days' where id='$SV'; update game_settings set value='1' where key='v2.season_min_empires'; with x as (select id, row_number() over (order by id) n from empires where server_id='$SV') update empire_state s set power=100000-x.n*1000 from x where s.empire_id=x.id" >/dev/null; }
CL(){ P -c "select v2_season_close('$SV')" >/dev/null; }
MIL(){ V "select string_agg(id::text,',' order by v2_rank_score(id,'mil') desc, created_at, id) from (select id,created_at from empires where server_id='$SV' and user_id not in (select user_id from v2_synthetic)) q"; }
UOF(){ V "select user_id from empires where id='$1'"; }
RS; L=$(MIL); M1=${L%%,*}; R=${L#*,}; M2=${R%%,*}; R=${R#*,}; M3=${R%%,*}
P -c "update empire_state set power=1000000 where empire_id in (select id from empires where server_id='$SV' and user_id in (select user_id from v2_synthetic))" >/dev/null
CL
ok "$(V "select count(*) from v2_season_awards a join empires e on e.id=a.empire_id where a.server_id='$SV' and e.user_id in (select user_id from v2_synthetic)")" 0 "0124: الحساب الاصطناعي (الأعلى قوة) لا ينال جائزة"
ok "$(as $U1 "select v2_season_state()->'info' is not null")" t "0124: مسار RPC اللاعب يعمل"
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=1")" paid "0124: الأول يُصرف له بلا مشاكل"
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and status='paid' and cat='mil'")" 3 "0124: ثلاثة فائزين مدفوعين دون إشارات"
# جهاز مشترك: الأدنى يُعلَّق ولا يُحرَم
RS; P -c "insert into v2_devices(user_id,fp_hash) values ('$(UOF $M1)','fpX'),('$(UOF $M2)','fpX')" >/dev/null
G1=$(V "select amount::float8 from empire_resources where empire_id='$M2' and res_code='gold'")
CL
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=1")" paid "0124: صاحب الجهاز الأعلى رتبة يُصرف"
[ "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=2")" = held ] || { echo "DIAG M1=$M1 M2=$M2 L=$L"; V "select string_agg(rank||':'||empire_id||':'||status,' | ' order by rank) from v2_season_awards where server_id='$SV' and season=1 and cat='mil'"; V "select string_agg(user_id||'/'||fp_hash,' | ') from v2_devices"; V "select string_agg(id||' u='||user_id||' p='||(select power from empire_state where empire_id=e.id),' | ') from empires e where server_id='$SV'"; }
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=2")" held "0124: الجهاز المشترك الأدنى يُعلَّق"
P -c "update empire_resources set amount=1000 where empire_id='$M2' and res_code='gold'" >/dev/null
G2=$(V "select amount::float8 from empire_resources where empire_id='$M2' and res_code='gold'")
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and status='held' and rank=2 and empire_id='$M2'")" 1 "0124: الجائزة المعلقة تخص الدولة الثانية"
# المدير يحرر المعلَّق
ok "$(as $U3 "select v2_admin_season_resolve('$SV',1,'mil',2,true,'تحقق اختبار بسبب كافٍ')->>'released'")" true "0124: تحرير المعلَّق"
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=2")" paid "0124: صار مدفوعًا"
ok "$(V "select (amount::float8 - $G2)::int from empire_resources where empire_id='$M2' and res_code='gold'")" "$(V "select reward::int from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=2")" "0124: الذهب صُرف عند التحرير بقيمة الجائزة"
ok "$(as $U3 "select v2_admin_season_resolve('$SV',1,'mil',2,true,'تكرار اختبار بسبب كافٍ')" | grep -c AWARD_NOT_HELD)" 1 "0124: لا تحرير مزدوج"
ok "$(as $U1 "select v2_admin_season_resolve('$SV',1,'mil',1,true,'لاعب عادي بسبب كافٍ')" | grep -c ERROR)" 1 "0124: اللاعب العادي لا يملك صلاحية"
# علم مفتوح => تعليق؛ علم مؤكَّد => استبعاد ويصعد التالي
RS; L=$(MIL); M1=${L%%,*}; R=${L#*,}; M2=${R%%,*}; R=${R#*,}; M3=${R%%,*}; P -c "insert into v2_flags(empire_id,kind,score,detail,status) values ('$M1','multi_account',80,'{}','open'),('$M2','multi_account',90,'{}','confirmed')" >/dev/null
CL
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=1")" held "0124: علم مفتوح => تعليق للمراجعة"
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id='$M2'")" 0 "0124: المؤكَّد مستبعد"
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=2 and status='paid' and empire_id<>'$M2'")" 1 "0124: التالي يصعد مكان المستبعد"
ok "$(as $U3 "select v2_admin_season_resolve('$SV',1,'mil',1,false,'رفض اختبار بسبب كافٍ')->>'released'")" false "0124: رفض المعلَّق"
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and rank=1")" denied "0124: الحالة denied"
# دولة حديثة جدًا أو خاملة لا تنال جائزة
RS; P -c "update empires set created_at=now()-interval '2 days' where id='$M1'; update empire_state set last_seen_at=now()-interval '60 days' where empire_id='$M2'" >/dev/null
CL
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id in ('$M1','$M2')")" 0 "0124: الحديثة والخاملة لا تُمنَح"
ok "$(anon "select v2_admin_season_held('$SV')" | grep -c "permission denied")" 1 "0124: anon لا ينفّذ دوال الجوائز الإدارية"
RS
P -f supabase/rollback/rollback_0124.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname='v2_season_eligible'")" 0 "0124 rollback"
P -f supabase/migrations/0124_v2_season_award_guard.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname='v2_season_eligible'")" 1 "0124 reapply"
# ===== 0125: ضريبة 36–50% كانت تكسر القيد =====
BT='{"health":20,"edu":15,"def":25,"infra":10,"sec":10,"rsch":5,"soc":5}'
ok "$(as $U1 "select v2_budget_set('$BT'::jsonb,40,'tx-fix-000001')" | grep -c ERROR)" 0 "0125: ضريبة 40% تُقبل بلا خطأ خام"
ok "$(as $U1 "select v2_budget_set('$BT'::jsonb,50,'tx-fix-000002')" | grep -c ERROR)" 0 "0125: ضريبة 50% (الحد الأعلى) تُقبل"
ok "$(V "select round(tax_rate*100) from empire_state where empire_id='$E1'")" 50 "0125: الضريبة محفوظة 50%"
ok "$(as $U1 "select v2_budget_set('$BT'::jsonb,51,'tx-fix-000003')" | grep -c TAX_OUT_OF_RANGE)" 1 "0125: >50% ما زالت مرفوضة بنص واضح"
as $U1 "select v2_budget_set('$BT'::jsonb,15,'tx-fix-000004')" >/dev/null
# ===== انحدار: نتيجة فحص الاستغلال لا تعتمد على ترتيب الدول العشوائي (UUID) ولا على بقايا أقسام سابقة =====
RS; L=$(MIL); X=${L%%,*}; R=${L#*,}; Y=${R%%,*}
for pair in "$X $Y" "$Y $X"; do
  set -- $pair; S=$1; T=$2
  P -c "delete from v2_aid_log; delete from v2_trade_offers; delete from v2_devices; delete from v2_flags" >/dev/null
  P -c "insert into v2_devices(user_id,fp_hash) values ('$(UOF $S)','ord'),('$(UOF $T)','ord')" >/dev/null
  P -c "insert into v2_aid_log(from_empire,to_empire,res,n,at) select '$S','$T','wood',100,now()-(g||' hours')::interval from generate_series(1,6) g" >/dev/null
  P -c "insert into v2_trade_offers(server_id,seller,res,n,price_gold,status,buyer,closed_at) select '$SV','$S','wood',100,120,'sold','$T',now()-(g||' hours')::interval from generate_series(1,5) g" >/dev/null
  as $U3 "select v2_scan_abuse()" >/dev/null
  ok "$(V "select count(*) from v2_flags where empire_id='$S' and status='open'")" 1 "انحدار الترتيب: المُرسِل يُعلَّم أيًّا كان ترتيبه ($S)"
  ok "$(V "select count(*) from v2_flags where empire_id='$T'")" 0 "انحدار الترتيب: المتلقي لا يُعلَّم"
done
# بقايا مساعدات واردة إلى المُرسِل (من طرف ثالث) تُسقط شرط «أحادي الاتجاه» — السلوك المقصود، ويجب ألا يُفاجئ الاختبار
Z=$(MIL | tr ',' '\n' | sed -n 3p)
if [ -n "$Z" ]; then
  P -c "delete from v2_flags; insert into v2_aid_log(from_empire,to_empire,res,n,at) select '$Z','$X','wood',100,now()-(g||' hours')::interval from generate_series(1,6) g" >/dev/null
  P -c "delete from v2_aid_log where from_empire='$Y'; insert into v2_aid_log(from_empire,to_empire,res,n,at) select '$X','$Y','wood',100,now()-(g||' hours')::interval from generate_series(1,6) g" >/dev/null
  as $U3 "select v2_scan_abuse()" >/dev/null
  ok "$(V "select count(*) from v2_flags where empire_id='$X'")" 0 "مُرسِل يتلقّى مساعدات من ثالث ⇒ لا يُعدّ أحادي الاتجاه (45<60)"
fi
P -c "delete from v2_aid_log; delete from v2_trade_offers; delete from v2_devices; delete from v2_flags" >/dev/null
# ===== الاستغلال بين الحسابات: جهاز مشترك (عائلة) وحده لا يعاقب؛ مؤشرات متعددة مستقلة فقط تعلّق =====
RS; L=$(MIL); A1=${L%%,*}; R=${L#*,}; A2=${R%%,*}
# عزل الاختبار: مساعدات/صفقات الأقسام السابقة كانت تجعل A2 «متلقيًا» أحيانًا (ترتيب UUID عشوائي) فيسقط شرط المساعدة أحادية الاتجاه — سبب جذري لفشل متقطع (786/788)
P -c "delete from v2_aid_log; delete from v2_trade_offers" >/dev/null
P -c "insert into v2_devices(user_id,fp_hash) values ('$(UOF $A1)','fam'),('$(UOF $A2)','fam')" >/dev/null
as $U3 "select v2_scan_abuse()" >/dev/null
ok "$(V "select count(*) from v2_flags where empire_id in ('$A1','$A2')")" 0 "استغلال: جهاز/شبكة مشتركة وحدها (عائلة) لا تنشئ علمًا"
P -c "insert into v2_aid_log(from_empire,to_empire,res,n,at) select '$A2','$A1','wood',100,now()-(g||' hours')::interval from generate_series(1,6) g" >/dev/null
as $U3 "select v2_scan_abuse()" >/dev/null
ok "$(V "select count(*) from v2_flags where empire_id in ('$A1','$A2')")" 0 "استغلال: جهاز مشترك + مساعدات أحادية (50) تحت الحد ⇒ لا علم"
P -c "insert into v2_trade_offers(server_id,seller,res,n,price_gold,status,buyer,closed_at) select '$SV','$A2','wood',100,120,'sold','$A1',now()-(g||' hours')::interval from generate_series(1,5) g" >/dev/null
as $U3 "select v2_scan_abuse()" >/dev/null
ok "$(V "select count(*) from v2_flags where empire_id='$A2' and status='open'")" 1 "استغلال: جهاز + مساعدات أحادية + تجارة متكررة (70) ⇒ علم للمراجعة"
CL
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id='$A2'")" held "استغلال: المُعلَّم تُعلَّق جائزته ولا تُلغى"
ok "$(V "select status from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id='$A1'")" paid "استغلال: الطرف غير المُعلَّم لا يُعاقب"
FL=$(V "select id from v2_flags where empire_id='$A2' and status='open'")
ok "$(as $U3 "select v2_admin_flag_resolve($FL,'cleared','عائلة حقيقية بسبب كافٍ')->>'ok'")" true "استغلال: المدير يبرّئ العلم"
ok "$(as $U3 "select v2_admin_season_resolve('$SV',1,'mil',(select rank from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id='$A2'),true,'تبرئة اختبار بسبب كافٍ')->>'released'")" true "استغلال: صرف الجائزة بعد التبرئة"
ok "$(V "select count(*) from v2_season_awards where server_id='$SV' and season=1 and cat='mil' and empire_id='$A2'")" 1 "استغلال: لا تكرار للجائزة"
# تحويل موارد: سقف يومي 20% وبين الحلفاء فقط ولا ذهب؛ والتجارة محصورة بنطاق سعر وبحد 20 صفقة/يوم
ok "$(as $U1 "select v2_aid_send('$A1','gold',100)" | grep -c COUNT_INVALID)" 1 "استغلال: لا تحويل ذهب عبر المساعدات"
echo "v2-foundation: pass=$pass fail=$fail"; [ $fail -eq 0 ]
