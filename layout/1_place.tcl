# Floorplan, power grid and placement.
source layout/common.tcl
libs; lefs
read_verilog $OUT/npu_synth.v
link_design npu
read_sdc layout/constraints.sdc
setup

set W 1700; set H 1110; set M 17.5
initialize_floorplan -site CoreSite -die_area "0 0 $W $H" -core_area "$M $M [expr $W-$M] [expr $H-$M]"
source $P/make_tracks.tcl

# Weights along the top edge, inputs along the bottom; all pins face the logic.
set x0 40; set x1 [expr $W - 40 - 784.48]
set yb 33.6; set yt [expr $H - 33.6 - 118.78]
set where [list {u_ctrl.g_bank[0].u_w.u_mem} $x0 $yt R0  {u_ctrl.g_bank[1].u_w.u_mem} $x1 $yt R0 \
                {u_ctrl.g_bank[0].u_x.u_mem} $x0 $yb MX  {u_ctrl.g_bank[1].u_x.u_mem} $x1 $yb MX]
set block [ord::get_db_block]
foreach inst [$block getInsts] {
  if { ![[$inst getMaster] isBlock] } { continue }
  set n [string map {"\\" ""} [$inst getName]]
  set hit 0
  foreach {name x y o} $where {
    if { $n eq $name } { place_macro -macro_name [$inst getName] -location "$x $y" -orientation $o; set hit 1 }
  }
  if { !$hit } { error "no place for macro $n" }
}

add_global_connection -net VDD -pin_pattern {^VDD$} -power
add_global_connection -net VDD -pin_pattern {^VDD!$}
add_global_connection -net VDD -pin_pattern {^VDDARRAY!$}
add_global_connection -net VSS -pin_pattern {^VSS$} -ground
add_global_connection -net VSS -pin_pattern {^VSS!$}
global_connect
cut_rows -halo_width_x 26 -halo_width_y 10

set_voltage_domain -name CORE -power VDD -ground VSS
define_pdn_grid -name grid -voltage_domains CORE -pins {TopMetal1 TopMetal2}
add_pdn_ring -grid grid -layers {TopMetal1 TopMetal2} -widths 5.0 -spacings 2.0 -core_offsets 2.0
add_pdn_stripe -grid grid -layer Metal1 -width 0.44 -pitch 7.56 -offset 0 -followpins
add_pdn_stripe -grid grid -layer TopMetal1 -width 2.2 -pitch 75.6 -offset 13.6 -extend_to_core_ring
add_pdn_stripe -grid grid -layer TopMetal2 -width 2.2 -pitch 75.6 -offset 13.6 -extend_to_core_ring
add_pdn_connect -grid grid -layers {Metal1 TopMetal1}
add_pdn_connect -grid grid -layers {TopMetal1 TopMetal2}
# SRAM power pins are vertical Metal4 bars; Metal5 straps tie them to the grid.
define_pdn_grid -macro -name sram -voltage_domains CORE -cells $SRAM -grid_over_boundary
add_pdn_stripe -grid sram -layer Metal5 -width 2.8 -pitch 28.0 -offset 10.0
add_pdn_connect -grid sram -layers {Metal4 Metal5}
add_pdn_connect -grid sram -layers {Metal5 TopMetal1}
pdngen
check_power_grid -net VDD
check_power_grid -net VSS

set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.15
place_pins -hor_layers Metal3 -ver_layers Metal2
global_placement -density 0.66 -timing_driven -routability_driven
estimate_parasitics -placement
repair_design -verbose
detailed_placement
summary placed

write_db $OUT/1_place.odb
