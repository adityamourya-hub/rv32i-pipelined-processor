# =============================================================================
# build.tcl -- Vivado non-project batch flow for arty_rv32i_top (Arty A7-35T)
#   (cd programs && make demo)       # program image baked into the block RAMs
#   vivado -mode batch -source vivado/build.tcl [-tclargs <image.hex>]
# Reports: utilization (LUT/FF/BRAM), timing summary (WNS/Fmax), critical paths.
# STATUS: provided for reproduction; NOT executed here (Vivado not available).
# =============================================================================
set part   xc7a35ticsg324-1L
set top    arty_rv32i_top
set outdir vivado/out
set hex    [expr {[llength $argv] > 0 ? [lindex $argv 0] : "programs/build/demo/demo.hex"}]
file mkdir $outdir
source vivado/sources.tcl
read_verilog -sv $rtl_sources
set_property include_dirs [list rtl] [current_fileset]
read_xdc constraints/arty_a7_35t.xdc

synth_design -top $top -part $part -include_dirs rtl -generic INIT_FILE=\"[file normalize $hex]\"
write_checkpoint -force $outdir/post_synth.dcp
report_utilization -file $outdir/post_synth_utilization.rpt

opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force $outdir/post_route.dcp

report_utilization                -file $outdir/post_route_utilization.rpt
report_utilization -hierarchical  -file $outdir/post_route_utilization_hier.rpt
report_timing_summary -max_paths 10 -file $outdir/post_route_timing.rpt
report_timing -sort_by group -max_paths 10 -path_type full -file $outdir/critical_paths.rpt
report_methodology -file $outdir/methodology.rpt
report_drc         -file $outdir/drc.rpt

# Achievable Fmax estimate from the worst setup slack of the 20 ns core clock.
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set fmax [expr {1000.0 / (20.0 - $wns)}]
puts [format "TIMING: WNS=%.3f ns  -> estimated Fmax = %.1f MHz (core clock constrained to 50 MHz)" $wns $fmax]
if {$wns < 0} { error "Timing not met at 50 MHz (WNS=$wns)" }
write_bitstream -force $outdir/$top.bit
puts "BUILD COMPLETE: $outdir/$top.bit"
