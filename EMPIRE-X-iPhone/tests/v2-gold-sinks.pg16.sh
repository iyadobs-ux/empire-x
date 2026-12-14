#!/usr/bin/env bash
# اختبار 0126 (مصارف الذهب) على PG16 محلي: SIMDB=v2gs bash tests/v2-gold-sinks.pg16.sh — بيانات اصطناعية فقط
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; export SIMDB=${SIMDB:-v2gs}; DB=$SIMDB
bash tests/sim/reset.sh >/dev/null 2>&1
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }; pass=0; fail=0
ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V "update game_settings set value='1' where key='v2.sink_enabled'" >/dev/null
E=$(V "select id from empires order by id limit 1")
setg(){ V "update empire_resources set amount=$1 where empire_id='$E' and res_code='gold'" >/dev/null; V "update buildings set level=$2 where empire_id='$E'" >/dev/null; V "update empire_state set hq_level=$3 where empire_id='$E'" >/dev/null; V "insert into v2_sink_state(empire_id,settled_at) values ('$E',now()-interval '1 hour'-interval '1 minute') on conflict (empire_id) do update set settled_at=excluded.settled_at, total_maint=0, total_levy=0" >/dev/null; }
G(){ V "select round(amount) from empire_resources where empire_id='$E' and res_code='gold'"; }
# 1) تحت الحد: لا ضريبة ثروة؛ الصيانة صفر لأول 10 مستويات (حماية الجدد)
setg 100000 0 1; V "update buildings set level=1 where empire_id='$E' and ctid in (select ctid from buildings where empire_id='$E' limit 5)" >/dev/null; V "select v2_treasury_sink('$E')" >/dev/null
ok "$(G)" 100000 "تحت الحد وبمستويات قليلة: لا خصم"
# 2) فوق الحد: ساعة واحدة = 0.4% من الفائض
setg 1150000 0 1; V "select v2_treasury_sink('$E')" >/dev/null
ok "$(G)" 1146000 "ضريبة ثروة 0.4% من الفائض فوق 150000×HQ لساعة واحدة"
# 3) سقف الساعات (12) وعدم الذهاب تحت الصفر
setg 1150000 0 1; V "update v2_sink_state set settled_at=now()-interval '30 hours' where empire_id='$E'" >/dev/null; V "select v2_treasury_sink('$E')" >/dev/null
ok "$(V "select (settled_at > now()-interval '19 hours' and settled_at < now()-interval '17 hours')::int from v2_sink_state where empire_id='$E'")" 1 "التسوية تقتصر على 12 ساعة لكل استدعاء"
ok "$(V "select (amount>0 and amount<1150000)::int from empire_resources where empire_id='$E' and res_code='gold'")" 1 "الرصيد موجب ومخصوم"
# 4) إيقاف فوري
V "update game_settings set value='0' where key='v2.sink_enabled'" >/dev/null; setg 1150000 0 1; V "select v2_treasury_sink('$E')" >/dev/null
ok "$(G)" 1150000 "v2.sink_enabled=0 يوقف المصارف"
V "update game_settings set value='1' where key='v2.sink_enabled'" >/dev/null
# 5) صيانة: ذهب تحت الحد ومباني كثيرة => خصم صيانة فقط
setg 100000 40 2; V "select v2_treasury_sink('$E')" >/dev/null
ok "$(V "select (round(100000 - amount) > 0)::int from empire_resources where empire_id='$E' and res_code='gold'")" 1 "صيانة تتصاعد مع مجموع المستويات"
# 6) الأمان: لا تنفيذ من المصادقين ولا anon
ok "$(psql -X -qtA -d $DB -c "set role authenticated" -c "select v2_treasury_sink('$E')" 2>&1 | grep -c 'permission denied')" 1 "authenticated لا ينفّذ الدالة"
ok "$(psql -X -qtA -d $DB -c "set role anon" -c "select * from v2_sink_state" 2>&1 | grep -c 'permission denied')" 1 "anon لا يقرأ الحالة"
# 7) rollback
psql -X -q -d $DB -f supabase/rollback/rollback_0126.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname='v2_treasury_sink'")" 0 "rollback يزيل الدالة"
psql -X -q -d $DB -f supabase/migrations/0126_v2_gold_sinks.sql >/dev/null 2>&1; ok "$(V "select count(*) from pg_proc where proname='v2_treasury_sink'")" 1 "إعادة التطبيق تنجح"
echo "v2-gold-sinks: pass=$pass fail=$fail"
