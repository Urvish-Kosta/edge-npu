#!/usr/bin/env bash
# RTL to GDS. Needs PLATFORM (see fetch_pdk.sh) and OpenROAD, by default from PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PLATFORM:?set PLATFORM to the output of layout/fetch_pdk.sh}"
OPENROAD=${OPENROAD:-openroad}
L=build/layout
bash layout/synth.sh > /dev/null
for step in 1_place 2_cts 3_route 4_finish; do
  echo "$step"
  "$OPENROAD" -no_splash -threads "$(nproc)" -exit "layout/$step.tcl" > "$L/${step%%_*}.log" 2>&1 || { tail -5 "$L/${step%%_*}.log"; exit 1; }
done
python3 layout/gds.py "$PLATFORM" "$L/npu.def" "$L/npu.gds"
