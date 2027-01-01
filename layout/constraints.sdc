# 100 MHz. The bus partner is assumed to share a similar clock tree (io_clk), and
# to use 30% of the period on its side.
set period 10.0
create_clock -name clk -period $period [get_ports clk]
create_clock -name io_clk -period $period
set_clock_latency 1.4 [get_clocks io_clk]
set_clock_uncertainty -setup 0.25 [all_clocks]
set_clock_uncertainty -hold 0.10 [all_clocks]
set_clock_transition 0.15 [get_clocks clk]
set data_in {}
foreach p [all_inputs] {
  if { [lsearch {clk rst_n} [get_property $p full_name]] < 0 } { lappend data_in $p }
}
set_input_delay -max [expr 0.3 * $period] -clock io_clk $data_in
set_input_delay -min 0.3 -clock io_clk $data_in
set_output_delay -max [expr 0.3 * $period] -clock io_clk [all_outputs]
set_output_delay -min 0.7 -clock io_clk [all_outputs]
set_false_path -from [get_ports rst_n]
set_driving_cell -lib_cell sg13g2_buf_4 -pin X [all_inputs]
set_load 0.05 [all_outputs]
