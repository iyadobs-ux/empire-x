#!/usr/bin/env bash
# اختبار خطة استعادة صلاحيات 0142: لقطة (docs/v2/tools/privs_snapshot.sql) -> 0142 -> rollback_0142 -> سكربت الاستعادة => تطابق ACL كل كائن موجود قبل 0142.
cd "$(dirname "$0")/.."; export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; SRC=${SRCDB:-v2b8}; DB=${DBN:-v2pr_$$}
pass=0; fail=0; ok(){ if [ "$1" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $3 (got '$1' want '$2')"; fi; }
V(){ psql -X -qtA -d $DB -c "$1" 2>&1 | tail -1; }
ap(){ psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $1 >/dev/null 2>&1; echo $?; }
[ -z "$KEEP" ] && trap 'dropdb --if-exists $DB 2>/dev/null' EXIT
dropdb --if-exists $DB 2>/dev/null; createdb -T $SRC $DB || exit 1
for f in supabase/migrations/01{27,28,29,30,31,32,33,34,35,36,37,38,39}_*.sql supabase/migrations/0140_*.sql supabase/migrations/0141_*.sql; do ap $f >/dev/null; done
# حالة تشبه Staging: anon يقرأ الجداول (الصلاحيات الافتراضية) والتسلسلات
V "do \$\$ declare r record; begin for r in select oid::regclass t,relkind k from pg_class where relnamespace='public'::regnamespace and relkind in('r','v','S') loop if r.k='S' then execute format('grant usage,select on %s to anon',r.t); else execute format('grant select on %s to anon',r.t); end if; end loop; end \$\$" >/dev/null
psql -X -qtA -d $DB -c "alter default privileges for role postgres in schema public grant select on tables to anon" >/dev/null
SNAP=/tmp/privs_restore_$$.sql; psql -X -qtA -d $DB -f ../docs/v2/tools/privs_snapshot.sql > $SNAP
ok "$(grep -c '^revoke' $SNAP | awk '{print ($1>100)?1:0}')" 1 "اللقطة تغطي مئات الكائنات"
ok "$(grep -c 'default privileges' $SNAP | awk '{print ($1>=1)?1:0}')" 1 "اللقطة تشمل الصلاحيات الافتراضية"
psql -X -q -d $DB -c "create schema snap; create table snap.a as select 'r'::text k, c.oid::regclass::text nm, (select string_agg(x::text,',' order by x::text) from unnest(c.relacl) x) acl from pg_class c where relnamespace='public'::regnamespace and relkind in('r','p','v','m','S') union all select 'f', p.oid::regprocedure::text, (select string_agg(x::text,',' order by x::text) from unnest(p.proacl) x) from pg_proc p where pronamespace='public'::regnamespace and prokind in('f','p')" >/dev/null
psql -X -qtA -d $DB -c "create table snap.da as select defaclobjtype::text t, defaclacl::text a from pg_default_acl where defaclrole='postgres'::regrole and defaclnamespace='public'::regnamespace" >/dev/null
cmp(){ V "select count(*) from snap.a s left join (select 'r' k, c.oid::regclass::text nm, (select string_agg(x::text,',' order by x::text) from unnest(c.relacl) x) acl from pg_class c where relnamespace='public'::regnamespace and relkind in('r','p','v','m','S') union all select 'f', p.oid::regprocedure::text, (select string_agg(x::text,',' order by x::text) from unnest(p.proacl) x) from pg_proc p where pronamespace='public'::regnamespace and prokind in('f','p')) n on n.k=s.k and n.nm=s.nm where n.nm is null or n.acl is distinct from s.acl"; }
ok "$(cmp)" 0 "الأساس: لا فروق قبل أي تغيير"
ok "$(ap supabase/migrations/0142_v2_security_hardening_DRAFT.sql)" 0 "تطبيق 0142"
ok "$(cmp | awk '{print ($1>0)?1:0}')" 1 "0142 غيّر الصلاحيات فعلًا (تحقق صحة الاختبار)"
ok "$(ap supabase/rollback/rollback_0142.sql)" 0 "rollback_0142"
ok "$(ap $SNAP)" 0 "تنفيذ سكربت الاستعادة"
ok "$(cmp)" 0 "تطابق ACL كل كائن سابق بعد التراجع+الاستعادة"
ok "$(V "select count(*) from (select defaclobjtype::text t, defaclacl::text a from pg_default_acl where defaclrole='postgres'::regrole and defaclnamespace='public'::regnamespace) n full join snap.da s using (t) where n.a is distinct from s.a")" 0 "الصلاحيات الافتراضية مستعادة"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','v') and has_table_privilege('anon',c.oid,'select')" | awk '{print ($1>0)?1:0}')" 1 "anon يقرأ الجداول كما كان"
# إعادة تطبيق 0142 بعد الاستعادة (دورة كاملة) ثم تحقق أن الإغلاق عاد
ok "$(ap supabase/migrations/0142_v2_security_hardening_DRAFT.sql)" 0 "إعادة تطبيق 0142 بعد الاستعادة"
ok "$(V "select count(*) from pg_class c where relnamespace='public'::regnamespace and relkind in('r','v','S') and has_table_privilege('anon',c.oid,'select')")" 0 "الإغلاق عاد بعد إعادة التطبيق"
[ -z "$KEEP" ] && rm -f $SNAP; echo "v2-privs-restore: pass=$pass fail=$fail"
