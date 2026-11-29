#!/usr/bin/env bash
# يختبر قاعدة «طلب النسخ لمرة واحدة» (ops/backup/request_check.sh) بمستودع git مؤقت وواجهة GitHub وهمية.
set -u; ROOT=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d); trap 'rm -rf $T' EXIT
cd $T && git init -q r && cd r && git config user.email t@t && git config user.name t && mkdir -p ops/backup && cp "$ROOT/ops/backup/request_check.sh" ops/backup/ && echo WAIT > ops/backup-request.txt && git add -A && git commit -qm init
mkdir -p $T/bin; printf '#!/bin/sh\necho "${FAKE_ARTIFACTS:-0}"\n' > $T/bin/gh; chmod +x $T/bin/gh; export PATH=$T/bin:$PATH GITHUB_REPOSITORY=o/r
pass=0; fail=0; chk(){ exp=$1; name=$2; shift 2; GITHUB_OUTPUT=$T/out bash ops/backup/request_check.sh "$@" >/dev/null 2>&1; r=$(grep '^run=' $T/out | tail -1 | cut -d= -f2); rm -f $T/out; [ "$r" = "$exp" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL $name (expected $exp got $r)"; }; }
c0=$(git rev-parse HEAD); chk false "WAIT" $c0 $c0
printf "RUN $(date -u +%Y%m%d-%H%M)\n" > ops/backup-request.txt; git commit -qam req; c1=$(git rev-parse HEAD)
chk true "valid new request" $c0 $c1
FAKE_ARTIFACTS=1 chk false "already used" $c0 $c1
NOW_EPOCH=$(( $(date -u +%s)+3*3600 )) chk false "re-run 3h later" $c0 $c1
chk false "zero before" 0000000000000000000000000000000000000000 $c1
echo x > other; git add -A; git commit -qm o; c2=$(git rev-parse HEAD); chk false "push not adding request" $c1 $c2
printf "RUN $(date -u -d '-3 hours' +%Y%m%d-%H%M)\n" > ops/backup-request.txt; git commit -qam old; c3=$(git rev-parse HEAD); chk false "stale" $c2 $c3
printf "RUN $(date -u -d '+1 hour' +%Y%m%d-%H%M)\n" > ops/backup-request.txt; git commit -qam f; c4=$(git rev-parse HEAD); chk false "future" $c3 $c4
printf "RUN 1\n" > ops/backup-request.txt; git commit -qam b; c5=$(git rev-parse HEAD); chk false "bad format" $c4 $c5
printf "RUN 20261399-9999\n" > ops/backup-request.txt; git commit -qam b2; c6=$(git rev-parse HEAD); chk false "bad date" $c5 $c6
echo "BACKUP-REQUEST: $pass passed, $fail failed"; [ $fail = 0 ]
