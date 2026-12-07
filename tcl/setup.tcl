# Common JasperGold helpers. Run every script from the repository root.
# VERSION-DEPENDENT: command options differ between JasperGold releases ("help <command>").
set REPO [pwd]
if {![file exists $REPO/tcl/setup.tcl]} { error "run JasperGold from the repository root" }
set RESDIR $REPO/build/results
file mkdir $RESDIR
set RTL   {rtl/axi4_slave.sv}
set CORE  {fpv/env_protocol.sv fpv/forward_progress.sv fpv/data_integrity.sv fpv/fsm.sv fpv/top.sv}
set COV   {fpv/coverage.sv}
set SPUR  {fpv/spurious.sv}
set PROVE_LIMIT [expr {[info exists env(JG_TIME_LIMIT)] ? $env(JG_TIME_LIMIT) : "30m"}]

proc fpv_load {top files {defines {}} {elab {}}} {
  clear -all
  set dargs {}
  foreach d $defines { lappend dargs +define+$d }
  eval analyze -sv12 +incdir+fpv $dargs $files
  eval elaborate -top $top $elab
}
proc fpv_clock_reset {{clk ACLK} {rst RESETn_tool}} { clock $clk; reset -expression "!$rst" }
proc fpv_prove {} { global PROVE_LIMIT; set_prove_time_limit $PROVE_LIMIT; prove -all }
proc fpv_match {name patterns} {
  foreach p $patterns { if {[string match "*.$p" $name] || $name eq $p} { return 1 } }
  return 0
}
# Compare actual statuses with expectations; write build/results/<run>.status (PASS/FAIL).
#   cex: assertion labels that MUST fail   unreachable: cover labels that MUST be unreachable
#   only: judge just the expected-cex labels (bug runs)
proc fpv_judge {run {cex {}} {unreachable {}} {only 0}} {
  global RESDIR
  set bad {}; set seen {}; set nassert 0
  set fh [open $RESDIR/$run.status w]
  foreach p [get_property_list -include {type {assert cover}}] {
    set type [string tolower [lindex [get_property_info $p -list type] 0]]
    set st   [string tolower [lindex [get_property_info $p -list status] 0]]
    puts $fh "# $type $st $p"
    if {$type eq "assert"} {
      incr nassert
      if {[fpv_match $p $cex]} {
        lappend seen $p
        if {$st ni {cex ar_cex}} { lappend bad "expected cex, got $st: $p" }
      } elseif {!$only && $st ne "proven"} { lappend bad "expected proven, got $st: $p" }
    } elseif {!$only && ![string match "*:precondition*" $p]} {
      if {[fpv_match $p $unreachable]} {
        if {$st ne "unreachable"} { lappend bad "expected unreachable, got $st: $p" }
      } elseif {$st ne "covered"} { lappend bad "expected covered, got $st: $p" }
    }
  }
  if {$nassert == 0} { lappend bad "no assertions found" }
  if {[llength $seen] < [llength $cex]} { lappend bad "some expected-cex labels were not found: $cex" }
  foreach b $bad { puts $fh "# MISMATCH $b" }
  set verdict [expr {[llength $bad] ? "FAIL" : "PASS"}]
  puts $fh $verdict
  close $fh
  report -summary
  report -results -file $RESDIR/$run.report -force
  puts "FPV_JUDGE $run : $verdict ([llength $bad] mismatches against expected results)"
  return $verdict
}
proc fpv_exit {} { global env; if {[info exists env(JG_BATCH)]} { exit -force } }
