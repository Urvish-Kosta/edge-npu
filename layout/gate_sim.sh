#!/usr/bin/env bash
# Run the RTL testbench on a gate-level netlist. usage: gate_sim.sh NETLIST JOB...
set -euo pipefail
cd "$(dirname "$0")/.."
net=$1; shift
bash layout/gate_model.sh "$net" build/layout/gates.v
verilator --cc --exe --build -O3 -Wno-fatal -Wno-lint --x-initial unique -CFLAGS -O1 --top-module npu \
  --Mdir build/gates build/layout/gates.v tb/sram_macro.v "$PWD/tb/tb_npu.cpp" > /dev/null
build/gates/Vnpu fast 1 "$@" | tail -1
build/gates/Vnpu stall 9 "$@" | tail -1
