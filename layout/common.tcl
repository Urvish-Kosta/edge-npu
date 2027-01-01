# Technology, libraries and helpers shared by all layout steps.
set P $::env(PLATFORM)
set OUT build/layout
set SRAM RM_IHPSG13_1P_256x64_c2_bm_bist
proc libs {} {
  global P SRAM
  define_corners slow fast typ
  foreach {c v m} {slow slow_1p08V_125C slow_1p08V_125C fast fast_1p32V_m40C fast_1p32V_m55C typ typ_1p20V_25C typ_1p20V_25C} {
    read_liberty -corner $c $P/lib/sg13g2_stdcell_$v.lib
    read_liberty -corner $c $P/lib/${SRAM}_$m.lib
  }
}
proc lefs {} {
  global P SRAM
  read_lef $P/lef/sg13g2_tech.lef
  read_lef $P/lef/sg13g2_stdcell.lef
  read_lef $P/lef/$SRAM.lef
}
proc setup {} {
  set ::env(MIN_ROUTING_LAYER) Metal2
  set ::env(MAX_ROUTING_LAYER) Metal5
  global P
  source $P/setRC.tcl
  set_dont_use {sg13g2_lgcp_1 sg13g2_sighold sg13g2_slgcp_1 sg13g2_dfrbp_2}
}
proc summary {name} {
  puts "== $name"
  foreach c {slow typ fast} {
    puts [format "TIMING %s corner=%s setup_wns=%.3f hold_wns=%.3f" $name $c \
      [worst $c max] [worst $c min]]
  }
}
proc worst {c d} {
  # find_timing_paths does not honour the corner in this release
  return [expr 1e9 * [sta::worst_slack_corner [sta::find_corner $c] $d]]
}
