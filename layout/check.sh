#!/usr/bin/env bash
# Checks on the finished layout: design rules, layout versus schematic, and the
# testbench on the final gates.
set -uo pipefail
cd "$(dirname "$0")/.."
: "${PLATFORM:?}"
L=build/layout; fail=0
export IHP_DRC=${IHP_DRC:-$(bash layout/fetch_drc.sh build/ihp_drc)}
rm -f $L/drc_summary.txt
for deck in antenna minimal; do
  bash layout/drc.sh $L/npu.gds $L/drc $deck > $L/drc_$deck.log 2>&1 || { echo "$deck deck did not finish"; fail=1; continue; }
  python3 layout/count_drc.py $L/drc/$deck.lyrdb $deck | tee -a $L/drc_summary.txt || fail=1
done
python3 layout/lvs.py "$PLATFORM" $L/npu.gds $L/npu.cdl $L/lvs.lvsdb > $L/lvs.log 2>&1
tail -1 $L/lvs.log; grep -q "Netlists match" $L/lvs.log || fail=1
bash layout/gate_sim.sh $L/npu_final.v $(ls build/rand/*.img | sed 's/.img//' | head -25) build/digits/digits | tee $L/gate_sim.log || fail=1
exit $fail
