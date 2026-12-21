#!/usr/bin/env bash
# الجولة 4 (إغلاق الدفعة 13): (1) استغلال الغياب المتعمد وسقف الصيانة 12س، (2) تبريد تكرار الاستهداف (مسطّح 0140، علم مغلق)، (3) ترتيب التراجع/إعادة التطبيق 0140+0141+0142 على قاعدة جديدة، لا فقد موارد ولا مكافآت مكررة.
# PG16 محلي فقط: PGHOST=/tmp/pg5461 PGPORT=5461 PGUSER=postgres bash tests/v2-econ-round4.pg16.sh
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=v2econr4_$$; trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/pgdb_$DB' EXIT
pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
K(){ echo "k$RANDOM$RANDOM$RANDOM"; }
M0=supabase/migrations/0140_v2_econ_closure_DRAFT.sql; M1=supabase/migrations/0141_v2_econ_exploit_guard_DRAFT.sql; M2=supabase/migrations/0142_v2_security_hardening_DRAFT.sql
R0=supabase/rollback/rollback_0140.sql; R1=supabase/rollback/rollback_0141.sql; R2=supabase/rollback/rollback_0142.sql
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $1 -f $2 >/dev/null 2>&1; echo $?; }
ON(){ V "update game_settings set value='$2'::jsonb where key='$1'" >/dev/null; }
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || { echo "no source db $SRC"; exit 1; }
mapfile -t B < <(psql -X -qtA -F' ' -d $DB -c "select uid||' '||eid from sim_bots order by uid limit 14")
U(){ echo ${B[$1]% *}; }; E(){ echo ${B[$1]#* }; }
setup_(){ V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices; insert into v2_troops(empire_id,code,n) select empire_id,'infantry',300000 from empire_state on conflict (empire_id,code) do update set n=300000; update empire_resources set amount=1000000 where res_code in ('gold','wood','stone','iron','food'); update game_settings set value='0' where key in ('v2.match_min_ratio','v2.attack_cooldown_min','v2.shield_h_per_defeat','v2.loot_min_ratio'); update v2_troops set n=100 where code='infantry' and empire_id in ('$(E 1)','$(E 5)','$(E 9)','$(E 10)','$(E 11)')" >/dev/null; }

ok "$(ap $DB $M0)" 0 "تطبيق 0140"; ok "$(ap $DB $M1)" 0 "تطبيق 0141"; ok "$(ap $DB $M2)" 0 "تطبيق 0142"
V "update empire_state set protection_state='ended'; delete from v2_battles; delete from v2_devices" >/dev/null
# ===== 1) استغلال الغياب المتعمد: نشط مقابل غائب (نفس المباني، 30 يومًا) =====
ON v2.econ_iron_on 1
A=$(E 0); Z=$(E 1)
for X in $A $Z; do V "update empires set created_at=now()-interval '200 days' where id='$X'; delete from v2_econ_state where empire_id='$X'; delete from v2_troops where empire_id='$X'; update empire_resources set amount=1000000 where empire_id='$X'; update buildings set level=0 where empire_id='$X'; update buildings set level=20 where empire_id='$X' and code in ('mine','farm','hq','barracks','market'); insert into v2_econ_state(empire_id,iron_settled_at) values ('$X', now()); update empire_state set last_settled_at=now() where empire_id='$X'" >/dev/null; done
shift_(){ V "update empire_state set last_settled_at=last_settled_at-interval '$2 hours' where empire_id='$1'; update v2_econ_state set iron_settled_at=iron_settled_at-interval '$2 hours' where empire_id='$1'; select v2_settle_at('$1', now())" >/dev/null; }
prep_(){ V "delete from v2_econ_state where empire_id='$1'; update empire_resources set amount=$2 where empire_id='$1'; insert into v2_econ_state(empire_id,iron_settled_at) values ('$1', now()); update empire_state set last_settled_at=now() where empire_id='$1'" >/dev/null; }
IR_(){ V "select amount::bigint from empire_resources where empire_id='$1' and res_code='iron'"; }
# المرحلة P: إنتاج الحديد وحده (الصيانة مغلقة، مخزن 0)
ON v2.econ_iron_on 0; prep_ $A 0; prep_ $Z 0
for i in $(seq 1 720); do shift_ $A 1; done; shift_ $Z 720
PRA=$(IR_ $A); PRZ=$(IR_ $Z)
# المرحلة M: الصيانة وحدها (مخزن كبير؛ الإنتاج مضمَّن لكنه مقيَّد بالسقف)
ON v2.econ_iron_on 1; prep_ $A 100000; prep_ $Z 100000; IRON0=100000
for i in $(seq 1 720); do shift_ $A 1; done; shift_ $Z 720
PA=$(V "select iron_paid::bigint from v2_econ_state where empire_id='$A'"); PZ=$(V "select iron_paid::bigint from v2_econ_state where empire_id='$Z'")
echo "RH=$(IR_ $A)"; echo "نشط: إنتاج=$PRA صيانة=$PA | غائب: إنتاج=$PRZ صيانة=$PZ"
ok "$(( PRA > 0 && PRZ > 0 ? 1:0 ))" 1 "الإنتاج موجود في الحالتين (قياس صالح)"
ON v2.econ_iron_on 0; prep_ $A 0; shift_ $A 1; RH=$(IR_ $A); ON v2.econ_iron_on 1   # إنتاج ساعة واحدة (مخزن 0 => غير مقيّد بالسقف)
echo "RH=$RH PRZ=$PRZ"; HC=$(python3 -c "print($PA/720)")   # تكلفة صيانة ساعة
ok "$(python3 -c "print(1 if abs($PRZ/$RH-12)<1.0 else 0)")" 1 "الغائب: ساعات الإنتاج المعتمدة = 12 (سقف max_offline_h)"
ok "$(python3 -c "print(1 if abs($PZ/$HC-12)<0.3 else 0)")" 1 "الغائب: ساعات الصيانة المدفوعة = 12 (تطابق السقفين => لا ميزة ولا عقوبة من الغياب)"
ok "$(( PA == 300000 ? 1:0 ))" 1 "النشط: 720 ساعة صيانة كاملة (=300000)"
ok "$(python3 -c "print(1 if $PZ <= $PA/60+1 else 0)")" 1 "الغائب يدفع 1/60 مما يدفعه النشط وينتج 12س فقط (لا يربح شيئًا من الغياب)"
# جدولة متعمدة: عودة كل 13س (فجوة > 12س)
Y=$(E 2); V "update empires set created_at=now()-interval '200 days' where id='$Y'; delete from v2_troops where empire_id='$Y'; update buildings set level=0 where empire_id='$Y'; update buildings set level=20 where empire_id='$Y' and code in ('mine','farm','hq','barracks','market')" >/dev/null
ON v2.econ_iron_on 0; prep_ $Y 0; shift_ $Y 13; PRY=$(IR_ $Y)
ON v2.econ_iron_on 1; prep_ $Y 100000; for i in $(seq 1 55); do shift_ $Y 13; done; PY=$(V "select iron_paid::bigint from v2_econ_state where empire_id='$Y'")
ok "$(python3 -c "print(1 if abs($PRY/$RH-12)<1.0 else 0)")" 1 "عودة بعد 13س: إنتاج 12س فقط"
ok "$(python3 -c "print(1 if abs($PY/$HC-660)<7 else 0)")" 1 "عودة كل 13س ×55: صيانة 660س = إنتاج 660س (12س لكل زيارة) — لا استغلال بتوقيت الدخول"
# عودة قبل ساعة كاملة لا تؤخر المؤشر (لا هروب من الكسور)
W=$(E 3); V "update empires set created_at=now()-interval '200 days' where id='$W'; delete from v2_econ_state where empire_id='$W'; insert into v2_econ_state(empire_id,iron_settled_at) values ('$W', now()-interval '59 minutes')" >/dev/null
for i in 1 2 3; do V "select v2_econ_settle('$W')" >/dev/null; done
ok "$(V "select (iron_settled_at < now()-interval '58 minutes')::int from v2_econ_state where empire_id='$W'")" 1 "تسويات متكررة <1س لا تُقدّم المؤشر (لا تهرب من الكسر)"
ok "$(V "select count(*) from empire_resources where amount<0")" 0 "لا أرصدة سالبة"
ON v2.econ_iron_on 0
# ===== 2) تبريد تكرار الاستهداف =====
setup_(){ V "delete from v2_battles; delete from v2_devices; delete from v2_idem; update empire_state set protection_state='ended'; insert into v2_troops(empire_id,code,n) select empire_id,'infantry',300000 from empire_state on conflict (empire_id,code) do update set n=300000; update empire_resources set amount=1000000 where res_code in ('gold','wood','stone','iron','food'); update game_settings set value='0' where key in ('v2.match_min_ratio','v2.attack_cooldown_min','v2.shield_h_per_defeat','v2.loot_min_ratio'); update v2_troops set n=100 where code='infantry' and empire_id in ('$(E 1)','$(E 5)','$(E 9)')" >/dev/null; }
setup_; T=$(E 1)
ok "$(V "select value from game_settings where key='v2.econ_repeat_cd_on'")" 0 "علم التبريد افتراضيًا 0"
as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" >/dev/null; as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" >/dev/null
ok "$(V "select count(*) from v2_battles where attacker='$(E 2)' and defender='$T'")" 2 "علم مغلق: نفس المهاجم يكرر الهدف كما كان"
ON v2.econ_repeat_cd_on 1; V "delete from v2_battles" >/dev/null
r1=$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','repk-0000001')")
ok "$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" | grep -o TARGET_REPEAT_COOLDOWN)" TARGET_REPEAT_COOLDOWN "نفس المهاجم لنفس الهدف خلال 48س مرفوض"
ok "$(as $(U 3) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "مهاجم آخر لنفس الهدف مسموح (الحرب مع الآخرين لا تتأثر)"
ok "$(as $(U 2) "select v2_attack('$(E 5)','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "نفس المهاجم لهدف آخر مسموح"
ok "$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','repk-0000001')")" "$r1" "إعادة نفس المفتاح (idempotent) تعيد الاستجابة الأصلية"
V "update v2_battles set at=now()-interval '49 hours' where attacker='$(E 2)' and defender='$T'" >/dev/null
ok "$(as $(U 2) "select v2_attack('$T','{\"infantry\":200000}','$(K)')" | grep -c battle_id)" 1 "بعد 49س يُسمح من جديد"
# هجوم خاسر لا يُفعّل التبريد (التبريد لانتصار فقط)
setup_; V "update v2_troops set n=1 where code='infantry' and empire_id='$(E 6)'" >/dev/null
as $(U 6) "select v2_attack('$(E 9)','{\"infantry\":1}','$(K)')" >/dev/null
ok "$(as $(U 6) "select v2_attack('$(E 9)','{\"infantry\":1}','$(K)')" | grep -c TARGET_REPEAT_COOLDOWN)" 0 "مهاجم خاسر لا يتبرّد"
# تزامن: نفس المهاجم بـ8 مفاتيح مختلفة على نفس الهدف => نجاح واحد فقط في أسوأ الأحوال؟ (القيد غير مقفول: نوثّق النتيجة)
setup_; T4=$(E 5); V "update v2_troops set n=100 where code='infantry' and empire_id='$T4'" >/dev/null
for i in 1 2 3 4 5 6 7 8; do (as $(U 2) "select v2_attack('$T4','{\"infantry\":1000}','$(K)')" >/dev/null) & done; wait
CW=$(V "select count(*) from v2_battles where attacker='$(E 2)' and defender='$T4' and win")
echo "تزامن 8 طلبات من نفس المهاجم: انتصارات=$CW"
ok "$(( CW <= 1 ? 1:0 ))" 1 "تزامن: التبريد يسمح بنجاح واحد فقط على الهدف نفسه"
ON v2.econ_repeat_cd_on 0
# ===== 3) apply -> rollback(مرتب) -> reapply على قاعدة جديدة، بلا فقد موارد ولا مكافآت مكررة =====
D2=v2econr4b_$$; dropdb --if-exists $D2 2>/dev/null; createdb -T $SRC $D2
snap(){ psql -X -qtA -d $1 -c "select md5(string_agg(empire_id::text||res_code||amount::text, ',' order by empire_id,res_code)) from empire_resources" ; }
S0=$(snap $D2); ok "$(ap $D2 $M0)" 0 "0140 apply"; ok "$(ap $D2 $M1)" 0 "0141 apply"; ok "$(ap $D2 $M2)" 0 "0142 apply"
ok "$(snap $D2)" "$S0" "الأعلام مغلقة: موارد كل الإمبراطوريات كما هي بعد التطبيق"
ok "$(ap $D2 $R2)" 0 "rollback 0142"; ok "$(ap $D2 $R1)" 0 "rollback 0141"; ok "$(ap $D2 $R0)" 0 "rollback 0140"
ok "$(snap $D2)" "$S0" "موارد كما هي بعد التراجع الكامل"
ok "$(psql -X -qtA -d $D2 -c "select count(*) from pg_proc where proname in ('v2_attack_core','v2_guard_flow','v2_econ_settle')")" 0 "التراجع أزال النواة المعاد تسميتها والدوال الجديدة"
ok "$(psql -X -qtA -d $D2 -c "select count(*) from pg_proc where proname='v2_attack'")" 1 "v2_attack الأصلية عادت"
ok "$(ap $D2 $M0)" 0 "0140 reapply"; ok "$(ap $D2 $M1)" 0 "0141 reapply"; ok "$(ap $D2 $M2)" 0 "0142 reapply"
ok "$(snap $D2)" "$S0" "إعادة التطبيق: لا فقد موارد"
# ترتيب خاطئ: تراجع 0140 قبل 0141 يجب أن يفشل أو يحافظ على الاتساق
ok "$(ap $D2 $R0)" 0 "تراجع 0140 قبل 0141 (ترتيب خاطئ): ينجح بلا كسر أو يفشل نظيفًا"
ok "$(psql -X -qtA -d $D2 -c "select count(*) from pg_proc where proname='v2_attack'")" 1 "v2_attack موجودة بعد ترتيب خاطئ"
# حزمة البداية لا تُمنح مرتين عبر تراجع/إعادة تطبيق
D3=v2econr4c_$$; dropdb --if-exists $D3 2>/dev/null; createdb -T $SRC $D3; ap $D3 $M0 >/dev/null; ap $D3 $M1 >/dev/null
X=$(psql -X -qtA -d $D3 -c "select eid from sim_bots order by uid limit 1")
psql -X -qtA -d $D3 -c "update game_settings set value='1'::jsonb where key='v2.econ_starter_on'; update empires set created_at=now()-interval '2 days' where id='$X'; update empire_resources set amount=0 where empire_id='$X' and res_code='iron'; select v2_econ_settle('$X')" >/dev/null
G1=$(psql -X -qtA -d $D3 -c "select amount::bigint from empire_resources where empire_id='$X' and res_code='iron'")
ap $D3 $R1 >/dev/null; ap $D3 $R0 >/dev/null; ap $D3 $M0 >/dev/null; ap $D3 $M1 >/dev/null
psql -X -qtA -d $D3 -c "update game_settings set value='1'::jsonb where key='v2.econ_starter_on'; update empire_resources set amount=0 where empire_id='$X' and res_code='iron'; select v2_econ_settle('$X')" >/dev/null
ok "$(psql -X -qtA -d $D3 -c "select amount::bigint from empire_resources where empire_id='$X' and res_code='iron'")" 0 "تراجع+إعادة تطبيق: لا حزمة بداية ثانية ($G1 مُنحت مرة واحدة)"
dropdb --if-exists $D2; dropdb --if-exists $D3
echo "PASS=$pass FAIL=$fail"; [ $fail = 0 ]
