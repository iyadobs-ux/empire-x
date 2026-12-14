#!/bin/bash
# سلسلتان متوازيتان (نواتان)
(for s in 7 11 12; do for sc in base EC; do python3 batch6_model.py $sc $s; done; done > /tmp/b6_a.log 2>&1) &
(for s in 7 11 12; do for sc in PR ALL; do python3 batch6_model.py $sc $s; done; done > /tmp/b6_b.log 2>&1) &
wait
