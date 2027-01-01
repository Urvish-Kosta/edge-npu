#!/usr/bin/env bash
# Design rules. usage: drc.sh GDS OUTDIR {antenna|minimal}
#   antenna  IHP's own antenna deck. Needs KLayout 0.30.5 or later and IHP_DRC.
#   minimal  IHP's minimal deck, in the Python version that comes with PLATFORM.
# IHP's full deck was tried as well, but its connectivity step did not finish within
# 45 minutes for this layout on a two-core machine.
set -euo pipefail
gds=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2")
if [ "$3" = minimal ]; then
  python3 "$PLATFORM/../../util/klayout_drc.py" --deck "$PLATFORM/drc/sg13g2_minimal_drc.py" --in-gds "$gds" --report-file "$out/minimal.lyrdb"
else
  : "${IHP_DRC:?set IHP_DRC to the output of layout/fetch_drc.sh}"
  json="$IHP_DRC/rule_decks/sg13g2_tech_default.json"
  "${KLAYOUT:-klayout}" -b -r "$IHP_DRC/rule_decks/antenna.drc" -rd input="$gds" -rd topcell=npu -rd report="$out/antenna.lyrdb" \
    -rd log="$out/antenna.log" -rd threads="$(nproc)" -rd run_mode=deep -rd drc_json="$json" -rd drc_json_default="$json"
fi
