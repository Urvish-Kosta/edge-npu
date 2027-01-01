# Clock tree, then setup and hold repair.
source layout/common.tcl
libs
read_db $OUT/1_place.odb
read_sdc layout/constraints.sdc
setup
estimate_parasitics -placement

repair_clock_inverters
clock_tree_synthesis -root_buf sg13g2_buf_8 -buf_list {sg13g2_buf_2 sg13g2_buf_4 sg13g2_buf_8} \
  -sink_clustering_enable -sink_clustering_size 20 -sink_clustering_max_diameter 60
set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets
detailed_placement
estimate_parasitics -placement
summary cts
repair_timing -setup -setup_margin 0.6 -repair_tns 100
repair_timing -hold -hold_margin 0.08
detailed_placement
check_placement -verbose
estimate_parasitics -placement
summary repaired
report_design_area
report_clock_skew
write_db $OUT/2_cts.odb
write_sdc -no_timestamp $OUT/2_cts.sdc
