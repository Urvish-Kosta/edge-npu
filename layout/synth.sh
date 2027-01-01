#!/usr/bin/env bash
# RTL to gate-level netlist for IHP SG13G2. Needs PLATFORM (see fetch_pdk.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PLATFORM:?}"; mkdir -p build/layout
YOSYS=${YOSYS:-$(command -v yosys || command -v yowasp-yosys)}
SRAM=RM_IHPSG13_1P_256x64_c2_bm_bist
LIB=sg13g2_stdcell_slow_1p08V_125C.lib
cp "$PLATFORM/lib/$LIB" build/layout/
grep -v '^\s*$' "$PLATFORM/verilog/$SRAM.v" | sed -n '/^module/,/A_BIST_BM;/p' > build/layout/sram_stub.v
echo endmodule >> build/layout/sram_stub.v
"$YOSYS" -q -w '.*' -l build/layout/synth.log -p "
  read_liberty -lib build/layout/$LIB
  read_verilog -lib build/layout/sram_stub.v
  read_verilog -sv -DSYNTHESIS -DIHP_SRAM $(ls rtl/*.sv | tr '\n' ' ')
  hierarchy -check -top npu
  synth -top npu -flatten -run begin:fine
  booth
  synth -top npu -run fine:check
  dfflibmap -liberty build/layout/$LIB
  abc -liberty build/layout/$LIB -D 5000 -dont_use sg13g2_lgcp_1 -dont_use sg13g2_sighold -dont_use sg13g2_slgcp_1 -dont_use sg13g2_dfrbp_2
  hilomap -hicell sg13g2_tiehi L_HI -locell sg13g2_tielo L_LO
  setundef -zero; splitnets; opt_clean -purge
  check -assert -mapped
  setattr -mod -unset keep_hierarchy *; flatten; opt_clean -purge
  tee -o build/layout/synth_stat.txt stat -liberty build/layout/$LIB
  write_verilog -noattr -noexpr -nohex -nodec build/layout/npu_synth.v"
