#!/usr/bin/env bash
# usage: run_days.sh FROM TO  (أيام المحاكاة، شريحة 8 ساعات ×3). استئنافي: يتجاهل الأيام الموجودة في sim_metrics.
cd "$(dirname "$0")/../.."; DB=${SIMDB:-v2sim}; f=/tmp/simrun_$$.sql; : > $f
for d in $(seq $1 $2); do for s in 0 1 2; do echo "select sim_slice($d,$s);" >> $f; done; echo "select sim_snapshot($d);" >> $f; done
PGOPTIONS='-c client_min_messages=warning' psql -X -q -tA -d $DB -f $f >/dev/null 2>/tmp/sim_err.txt; rm -f $f
