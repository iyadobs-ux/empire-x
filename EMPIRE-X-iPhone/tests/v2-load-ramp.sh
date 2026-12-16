#!/bin/bash
# اختبار حمل تدريجي محلي (قراءة 5 RPC + كتابة بناء) على v2load بعد v2-load.pg16.sh. الأرقام = خادم PG محلي بنواتين فقط، لا Staging/Production.
export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=postgres; DB=v2load; T=${T:-15}; LEVELS=${LEVELS:-"10 50 100 500 1000"}
for mode in read write; do f=/tmp/load.sql; [ $mode = write ] && f=/tmp/load_w.sql
 for c in $LEVELS; do rm -f /tmp/pgb_log*; out=$(pgbench -n -c $c -j 2 -T $T -l --log-prefix=/tmp/pgb_log -f $f $DB 2>&1)
  tps=$(echo "$out"|awk '/^tps/{print $3}'); fail=$(echo "$out"|grep -oE 'failed transactions: [0-9]+'|grep -oE '[0-9]+$'); okc=$(echo "$out"|grep -oE 'actually processed: [0-9]+'|grep -oE '[0-9]+$'); cerr=$(echo "$out"|grep -ciE 'connection.*failed|too many')
  read p50 p95 p99 <<<$(cat /tmp/pgb_log* 2>/dev/null | python3 -I -c "import sys;v=sorted(int(l.split()[2])/1000 for l in sys.stdin if l.strip());n=len(v);print(*(['%.0f'%v[min(n-1,int(n*q))] for q in (.5,.95,.99)] if n else ['-']*3))")
  echo "$mode clients=$c tps=$tps tx=$okc failed=$fail conn_err=$cerr p50=${p50}ms p95=${p95}ms p99=${p99}ms"; done; done
psql -qtA -d $DB -c "select 'neg_resources:'||count(*) from empire_resources where amount<0"
