#!/usr/bin/env bash
# خطة استعادة 0146: لقطة -> 0146 -> rollback_0146 -> سكربت الاستعادة => تطابق ACL كل كائن (جداول/تسلسلات/دوال) والصلاحيات الافتراضية.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=v2p6_$$; SRC=${SRCDB:-v2b8}
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }; ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
trap 'dropdb --if-exists $DB 2>/dev/null; rm -f /tmp/p6_$$.sql' EXIT
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
psql -X -q -d $DB -c "alter default privileges for role postgres in schema public grant execute on functions to service_role" -c "grant execute on function public.game_status() to anon" >/dev/null
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/014{0,1,2,3,4,5}_*.sql; do ap $f >/dev/null; done
psql -X -qtA -d $DB -f ../docs/v2/tools/privs_snapshot.sql > /tmp/p6_$$.sql
A="select string_agg(k||nm||coalesce(acl,'-'),'|' order by k,nm) from (select 'r' k,c.oid::regclass::text nm,(select string_agg(x::text,',' order by x::text) from unnest(c.relacl) x) acl from pg_class c where relnamespace='public'::regnamespace and relkind in('r','p','v','m','S') union all select 'f',p.oid::regprocedure::text,(select string_agg(x::text,',' order by x::text) from unnest(p.proacl) x) from pg_proc p where pronamespace='public'::regnamespace and prokind in('f','p')) z"
DA="select string_agg(defaclobjtype::text||defaclnamespace::text||defaclacl::text,'|' order by 1) from pg_default_acl where defaclrole='postgres'::regrole"
B=$(V "select md5(($A)||($DA))"); BA=$(V "select md5(($A))")
ok "$(ap supabase/migrations/0146_v2_final_acl_closure_DRAFT.sql)" 0 "تطبيق 0146"
ok "$([ "$(V "select md5(($A)||($DA))")" != "$B" ] && echo 1)" 1 "0146 غيّر الصلاحيات (صحة الاختبار)"
ok "$(ap supabase/rollback/rollback_0146.sql)" 0 "rollback_0146"
ok "$(ap /tmp/p6_$$.sql)" 0 "سكربت الاستعادة"
ok "$(V "select md5(($A))")" "$BA" "ACL كل الجداول والتسلسلات والدوال مطابقة حرفيًا للقطة قبل 0146"
ok "$(V "select count(*) from pg_proc p where pronamespace='public'::regnamespace and p.proname in ('v2_grant_ok','v2_shop_defs_chk','v2_purchases_receipt') and has_function_privilege('anon',p.oid,'execute')")" 3 "الدوال الثلاث عادت كما كانت قبل 0146"
ok "$(V "select count(*) from pg_proc where proname~'^v2_guard_' and has_function_privilege('service_role',oid,'execute')" | awk '{print ($1>0)?1:0}')" 1 "service_role على guard عاد"
ok "$(V "select count(*) from pg_default_acl where defaclrole='postgres'::regrole and defaclnamespace=0 and defaclobjtype='f'")" 0 "الافتراضي العام للدوال عاد للأصل"
echo "v2-privs-restore-0146: pass=$pass fail=$fail"
