# Global routing, timing repair with its wire lengths, then detailed routing.
source layout/common.tcl
libs
read_db $OUT/2_cts.odb
read_sdc $OUT/2_cts.sdc
setup
set_propagated_clock [get_clocks clk]
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.15

# First pass: only to learn realistic wire lengths. Placement estimates are off by
# up to 0.3 ns, enough to turn met hold checks into violations.
global_route -allow_congestion
estimate_parasitics -global_routing
summary before_repair
repair_design -slew_margin 25 -cap_margin 20
repair_timing -setup -setup_margin 0.1
repair_timing -hold -hold_margin 0.10
detailed_placement
check_placement

# Second pass: the routes that are kept.
global_route -guide_file $OUT/route.guide -congestion_iterations 50 -allow_congestion -verbose
repair_antennas sg13g2_antennanp -iterations 5
check_placement
estimate_parasitics -global_routing
summary global_route
write_db $OUT/3_grt.odb
detailed_route -output_drc $OUT/route_drc.rpt -output_maze $OUT/maze.log \
  -bottom_routing_layer Metal2 -top_routing_layer Metal5 -verbose 1 \
  -droute_end_iter 64 -drc_report_iter_step 5
write_db $OUT/3_route.odb
