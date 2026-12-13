#!/usr/bin/env bash
# يعيد بناء قاعدة المحاكاة المحلية v2sim من الصفر (خادم واحد، 42 لاعبًا اصطناعيًا) — محلي فقط
cd "$(dirname "$0")/../.."; export PGHOST=${PGHOST:-/tmp} PGPORT=${PGPORT:-5461} PGUSER=${PGUSER:-postgres}; DB=${SIMDB:-v2sim}; SV=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
bash tests/sim/setup_db.sh >/dev/null 2>&1
psql -X -q -d $DB -f tests/sim/sim_core.sql 2>&1 | grep -v NOTICE
psql -qtA -d $DB -c "insert into servers(id,name,max_players,status) values ('$SV','SIM',100,'open')" -c "select v2_seed_land('$SV',22)" >/dev/null
n=0; for i in 1 2 3 4 5 6 7; do for j in 1 2 3 4 5 6; do n=$((n+1)); for t in 1 2 3 4 5; do psql -qtA -d $DB -c "select sim_setup1($i,$j,$n*10+$t)" >/dev/null 2>&1 && break; done; done; done
psql -qtA -d $DB -c "select count(*) from sim_bots"
