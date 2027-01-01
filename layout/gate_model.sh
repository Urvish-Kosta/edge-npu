#!/usr/bin/env bash
# Turn a mapped netlist into plain Verilog for simulation, using the cell functions
# from the timing library. The usual testbench can then run on the real gates.
# usage: gate_model.sh NETLIST OUT
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PLATFORM:?}"
YOSYS=${YOSYS:-$(command -v yosys || command -v yowasp-yosys)}
mkdir -p build/layout
cp "$PLATFORM/lib/sg13g2_stdcell_typ_1p20V_25C.lib" build/layout/cells.lib
# Antenna and filler cells have no logic, and are missing a function on purpose.
"$YOSYS" -q -w '.*' -p "
  read_liberty -ignore_miss_func build/layout/cells.lib
  read_verilog -lib build/layout/sram_stub.v
  read_verilog $1
  hierarchy -top npu
  flatten; opt_clean
  select -assert-none t:sg13g2_*
  write_verilog -noattr $2"
