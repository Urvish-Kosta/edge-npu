# Filler cells, parasitic extraction and signoff timing.
source layout/common.tcl
libs
read_db $OUT/3_route.odb
read_sdc $OUT/2_cts.sdc
set_propagated_clock [get_clocks clk]
filler_placement {sg13g2_fill_1 sg13g2_fill_2 sg13g2_decap_4 sg13g2_decap_8}
global_connect
check_placement
define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file $P/rcx_patterns.rules
write_spef $OUT/npu.spef
foreach c {slow typ fast} { read_spef -corner $c $OUT/npu.spef }
summary signoff
foreach c {slow typ fast} {
  puts "== $c"
  report_check_types -corner $c -max_slew -max_cap -violators -format end
}
report_checks -corner slow -path_delay max -format full_clock_expanded -fields {slew cap fanout net}
report_clock_skew
report_design_area
report_cell_usage
check_power_grid -net VDD
check_power_grid -net VSS
# Metal density rules need dummy metal in empty areas. It is added after extraction, so
# its small effect on timing is not included.
density_fill -rules $P/fill.json
write_db $OUT/4_final.odb
write_def $OUT/npu.def
write_verilog $OUT/npu_final.v
write_verilog -include_pwr_gnd $OUT/npu_final_pg.v
exec sed {s/<\([0-9]*\)>/[\1]/g} $P/cdl/$SRAM.cdl > $OUT/sram.cdl
write_cdl -include_fillers -masters [list $P/cdl/sg13g2_stdcell.cdl $OUT/sram.cdl] $OUT/npu.cdl
