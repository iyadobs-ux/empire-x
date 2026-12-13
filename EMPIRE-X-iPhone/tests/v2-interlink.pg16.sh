#!/usr/bin/env bash
# اختبار تكامل كمّي (قبل/بعد) لسلاسل الترابط بين الأنظمة — نسخة معزولة من v2t (شغّل v2-foundation أولًا). محلي فقط.
set -uo pipefail; cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2x
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
as(){ psql -X -qtA -v ON_ERROR_STOP=1 -d $DB -c "set role authenticated" -c "select set_config('request.jwt.claim.sub','$1',false)" -c "$2" 2>&1 | awk '/ERROR/{print;e=1;exit} {l=$0} END{if(!e)print l}'; }
dropdb --if-exists $DB 2>/dev/null; createdb -T v2t $DB
U1=11111111-1111-1111-1111-111111111111; E1=$(V "select id from empires where user_id='$U1'")
B='{"health":20,"edu":15,"def":25,"infra":10,"sec":10,"rsch":5,"soc":5}'
# INT-1: قرار ⇒ ذهب ↓ ورضا ↑ فورًا
V "update empire_resources set amount=500000 where empire_id='$E1' and res_code='gold'; update empire_state set satisfaction=50,last_settled_at=now() where empire_id='$E1'; delete from v2_decision_log where empire_id='$E1'" >/dev/null
G0=$(V "select amount::int from empire_resources where empire_id='$E1' and res_code='gold'")
as $U1 "select v2_apply_decision('health_campaign','std','int-dec-000001')" >/dev/null
ok "$(V "select ($G0 - amount::int) from empire_resources where empire_id='$E1' and res_code='gold'")" 2000 "INT-1 القرار يخصم تكلفته (2000)"
ok "$(V "select round(satisfaction - 50)::int from empire_state where empire_id='$E1'")" 5 "INT-1 القرار الصحي يرفع الرضا +5 فورًا"
# INT-3: ضرائب 5/15/35/50 ⇒ الإيراد ↑ والرضا والاستقرار ↓ (رتابة صارمة)
for T in 5 15 35 50; do
  V "update empire_resources set amount=1000 where empire_id='$E1' and res_code='gold'; update empire_state set satisfaction=70,stability=60,last_settled_at=now()-interval '1 second' where empire_id='$E1'" >/dev/null
  as $U1 "select v2_budget_set('$B'::jsonb,$T,'int-tx-$T-00001')" >/dev/null
  V "update empire_resources set amount=1000 where empire_id='$E1' and res_code='gold'; update empire_state set satisfaction=70,stability=60,last_settled_at=now()-interval '1 second' where empire_id='$E1'" >/dev/null
  for d in 1 2 3 4 5 6 7; do V "select v2_settle_at('$E1', now()+interval '$d day')" >/dev/null; done
  eval "GOLD$T=$(V "select amount::int from empire_resources where empire_id='$E1' and res_code='gold'")"; eval "SAT$T=$(V "select satisfaction::int from empire_state where empire_id='$E1'")"; eval "STB$T=$(V "select stability::int from empire_state where empire_id='$E1'")"
done
ok "$([ $GOLD5 -lt $GOLD15 ] && [ $GOLD15 -lt $GOLD35 ] && [ $GOLD35 -lt $GOLD50 ] && echo yes)" yes "INT-3 الإيراد يزداد مع الضريبة ($GOLD5<$GOLD15<$GOLD35<$GOLD50)"
ok "$([ $SAT15 -gt $SAT35 ] && [ $SAT35 -gt $SAT50 ] && echo yes)" yes "INT-3 الرضا ينخفض مع الضريبة ($SAT15>$SAT35>$SAT50)"
ok "$([ $STB15 -gt $STB35 ] && [ $STB35 -gt $STB50 ] && echo yes)" yes "INT-3 الاستقرار ينخفض مع الضريبة ($STB15>$STB35>$STB50)"
as $U1 "select v2_budget_set('$B'::jsonb,15,'int-tx-reset-001')" >/dev/null
# INT-4: بحث ⇒ إنتاج وقوة عسكرية (عبر مضاعفات فعلية)
V "update v2_rsch_pool set rp=1000000 where empire_id='$E1'; update empire_resources set amount=900000 where empire_id='$E1' and res_code='gold'; delete from v2_rsch where empire_id='$E1'" >/dev/null
V "delete from v2_effect_instances where empire_id='$E1' and source like 'rsch:%'" >/dev/null; M0=$(V "select round(coalesce(sum(value),0)*1000)::int from v2_effect_instances where empire_id='$E1' and target='mod.prod_mult' and expires_at>now()"); W0=$(V "select round(v2_mil_mult('$E1')::numeric*1000)::int")
as $U1 "select v2_rsch_up('agri','int-rs-00001')" >/dev/null; as $U1 "select v2_rsch_up('military','int-rs-00002')" >/dev/null
M1=$(V "select round(coalesce(sum(value),0)*1000)::int from v2_effect_instances where empire_id='$E1' and target='mod.prod_mult' and expires_at>now()"); W1=$(V "select round(v2_mil_mult('$E1')::numeric*1000)::int")
ok "$([ $M1 -gt $M0 ] && echo yes)" yes "INT-4 بحث الزراعة يرفع مضاعف الإنتاج ($M0→$M1)"
ok "$([ $W1 -gt $W0 ] && echo yes)" yes "INT-4 التقنية العسكرية ترفع مضاعف القوة ($W0→$W1)"
# INT-5: كل أثر نشط مسجّل مركزيًا بمصدره (لا أثر بلا مصدر)
ok "$(V "select count(*) from v2_effect_instances where empire_id='$E1' and expires_at>now() and source is null")" 0 "INT-5 لا أثر نشط بلا مصدر"
ok "$(V "select (count(*)>0)::int from v2_effect_instances where empire_id='$E1' and expires_at>now()")" 1 "INT-5 آثار نشطة مسجلة مركزيًا"
echo "v2-interlink: pass=$pass fail=$fail"; [ $fail -eq 0 ]
