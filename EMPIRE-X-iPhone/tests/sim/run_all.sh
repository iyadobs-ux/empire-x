#!/usr/bin/env bash
# تشغيل 365 يومًا على دفعات 10 أيام، وانضمام دفعة لاعبين متأخرين عند اليوم 90 (لقياس فرص الجدد). تقدّم في /tmp/sim_progress.txt
cd "$(dirname "$0")/../.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=${SIMDB:-v2sim}
for a in $(seq ${1:-1} 10 361); do
  b=$((a+9)); [ $b -gt 365 ] && b=365
  if [ $a -eq 91 ]; then
    n=900; for i in 1 5; do for j in 1 2 3 4 5 6; do n=$((n+1)); for t in 1 2 3 4 5; do psql -qtA -d $DB -c "select sim_setup1($i,$j,$n*10+$t,90)" >/dev/null 2>&1 && break; done; done; done
    echo "late cohort: $(psql -qtA -d $DB -c "select count(*) from sim_bots where join_day=90")" >> /tmp/sim_progress.txt
  fi
  bash tests/sim/run_days.sh $a $b; echo "done $b $(date +%T)" >> /tmp/sim_progress.txt
done
