# Complexity-reduction metrics: the SAME property set (protocol + forward progress, i.e. every
# assertion in u_proto and u_fp) is proved on a design before and after each reduction.
#   c1_base      NUM_REGS=4                       reference point
#   c2_big       NUM_REGS=64                      BEFORE: realistic storage size, nothing abstracted
#   c3_big_cut   NUM_REGS=64 + stopat on storage  AFTER : data storage cut (abstraction, over-approximates)
#   c4_len3      NUM_REGS=4, AxLEN<=3             bound reduction (UNDER-approximation, not sound for 8-beat bursts)
# Output: build/results/complexity.csv and complexity.md. Reduction is only valid if the verdicts
# stay identical to the baseline (column same_as_base). Flop count and stopat syntax are
# VERSION-DEPENDENT; failures are reported as n/a and never counted as success.
source tcl/setup.tcl
set rows {}
set base_verdicts {}

proc flops {} {
  foreach q {{-list flops} {-list flop_count} {-list num_flops}} {
    if {![catch {set v [eval get_design_info $q]} r] && $r ne ""} { return [lindex $r 0] }
  }
  return n/a
}
proc target_props {} {
  set l {}
  foreach p [get_property_list -include {type assert}] {
    if {[string match "*u_proto.*" $p] || [string match "*u_fp.*" $p]} { lappend l $p }
  }
  return $l
}
proc measure {run defines cutregs} {
  global rows base_verdicts
  fpv_load axi4_fpv_top [concat $::RTL $::CORE] $defines
  fpv_clock_reset
  set cut ok
  if {$cutregs} {
    if {[catch {stopat axi4_fpv_top.u_dut.regs} msg]} { set cut "STOPAT_FAILED($msg)"; puts "WARNING $run: $cut" }
  }
  set props [target_props]
  set fl [flops]
  set_prove_time_limit $::PROVE_LIMIT
  # Tcl "time" (not "clock": JasperGold's own clock command shadows Tcl's)
  set us [lindex [time {foreach p $props { prove -property $p }}] 0]
  set ms [expr {$us / 1000.0}]
  set np 0; set nc 0; set no 0; set verd {}
  foreach p $props {
    set st [string tolower [lindex [get_property_info $p -list status] 0]]
    lappend verd "$p=$st"
    if {$st eq "proven"} { incr np } elseif {$st in {cex ar_cex}} { incr nc } else { incr no }
  }
  set verd [lsort $verd]
  if {$run eq "c1_base"} { set base_verdicts $verd }
  set same [expr {$verd eq $base_verdicts ? "yes" : "NO"}]
  if {$cut ne "ok"} { set same "NO(cut failed)" }
  lappend rows [list $run $fl [format %.1f [expr {$ms/1000.0}]] [llength $props] $np $nc $no $same]
  report -summary
}
measure c1_base    {} 0
measure c2_big     {FPV_NUM_REGS=64} 0
measure c3_big_cut {FPV_NUM_REGS=64} 1
measure c4_len3    {FPV_MAX_LEN=3} 0

set csv [open $RESDIR/complexity.csv w]
puts $csv "run,flops,prove_seconds,assertions,proven,cex,other,same_as_base"
foreach r $rows { puts $csv [join $r ,] }
close $csv
set md [open $RESDIR/complexity.md w]
puts $md "| run | flops | prove s | assertions | proven | cex | other | same verdicts as c1_base |"
puts $md "|---|---|---|---|---|---|---|---|"
foreach r $rows { puts $md "| [join $r { | }] |" }
close $md
puts "COMPLEXITY TABLE written to $RESDIR/complexity.md"
set fh [open $RESDIR/complexity.status w]
puts $fh [expr {[llength $rows] == 4 ? "PASS" : "FAIL"}]
close $fh
fpv_exit
