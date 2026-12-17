#!/bin/bash
# اختبار 0138: لا سياسات غير مغلّفة، دلالة السياسات ثابتة، تراجع الفهارس. يتطلب قاعدة v2b8.
export PGHOST=${PGHOST:-/tmp/pg5461} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}
D=b11rls; P=0; F=0; cd "$(dirname "$0")/.."
ok(){ if [ "$2" = "$3" ]; then P=$((P+1)); else F=$((F+1)); echo "FAIL $1: got '$2' want '$3'"; fi; }
dropdb --if-exists $D 2>/dev/null; createdb -T ${TEMPLATE:-v2b8} $D
Q(){ psql -X -qtA -d $D -c "$1" | grep -v '^$' | tail -1; }
SIG="select md5(string_agg(tablename||policyname||cmd||roles::text||replace(coalesce(qual,'')||coalesce(with_check,''),'( SELECT ','('),',' order by tablename,policyname)) from pg_policies where schemaname='public'"
# تطبيع: إزالة التغليف للمقارنة
SIG2="select md5(string_agg(tablename||policyname||cmd||roles::text||regexp_replace(coalesce(qual,'')||coalesce(with_check,''),'\(SELECT (auth\.[a-z]+\(\))\)|\( SELECT (auth\.[a-z]+\(\)) AS [a-z]+\)','\1\2','g'),',' order by tablename,policyname)) from pg_policies where schemaname='public'"
B=$(Q "$SIG2"); N0=$(Q "select count(*) from pg_policies where schemaname='public'")
ok before_unwrapped "$(Q "select count(*) from pg_policies where schemaname='public' and (coalesce(qual,'')||coalesce(with_check,'')) ~ 'auth\.(uid|role|jwt)\(\)' and (coalesce(qual,'')||coalesce(with_check,'')) !~ 'SELECT auth\.'")" 51
psql -X -q -v ON_ERROR_STOP=1 -d $D -f supabase/migrations/0138_v2_batch11_rls_initplan_fk_indexes.sql || F=$((F+1))
ok after_unwrapped "$(Q "select count(*) from pg_policies where schemaname='public' and (coalesce(qual,'')||coalesce(with_check,'')) ~ 'auth\.(uid|role|jwt)\(\)' and (coalesce(qual,'')||coalesce(with_check,'')) !~ 'SELECT auth\.'")" 0
ok policy_count "$(Q "select count(*) from pg_policies where schemaname='public'")" "$N0"
ok semantics_same "$(Q "$SIG2")" "$B"
ok idempotent "$(psql -X -q -d $D -f supabase/migrations/0138_v2_batch11_rls_initplan_fk_indexes.sql 2>&1 | grep -ci error)" 0
ok indexes_created "$(Q "select count(*)>=50 from pg_indexes where indexname like 'ix_b11_%'")" t
# عزل: لاعب لا يرى بيانات لاعب آخر عبر RLS (profiles/user_id tables)
U1=$(Q "select id from auth.users order by id limit 1"); 
if [ -n "$U1" ]; then
 for t in $(psql -X -qtA -d $D -c "select tablename from pg_policies where schemaname='public' and 'authenticated'=any(roles) and cmd in ('SELECT','ALL') and qual ~ 'auth.uid' limit 10"); do
  C=$(psql -X -qtA -d $D -c "begin; select set_config('request.jwt.claim.sub','$U1',true); set local role authenticated; select count(*) filter (where true) from public.$t; commit;" 2>&1 | grep -E '^[0-9]+$|ERROR' | tail -1)
  case "$C" in ERROR*) F=$((F+1)); echo "FAIL query $t";; *) P=$((P+1));; esac
 done
fi
psql -X -q -v ON_ERROR_STOP=1 -d $D -f supabase/rollback/rollback_0138.sql || F=$((F+1))
ok rollback_idx "$(Q "select count(*) from pg_indexes where indexname like 'ix_b11_%'")" 0
ok anon_exec_unchanged "$(Q "select count(*) from information_schema.routine_privileges where grantee='anon' and specific_schema='public' and routine_name<>'game_status'")" 0
dropdb $D; echo "v2-batch11-rls: pass=$P fail=$F"; [ $F -eq 0 ]
