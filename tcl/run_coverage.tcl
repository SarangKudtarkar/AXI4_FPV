source tcl/setup.tcl
set files [concat $RTL $CORE $COV]
# 1. functional cover points on the reference: all must be reachable
fpv_load axi4_fpv_top $files
fpv_clock_reset
fpv_prove
fpv_judge cov_functional
# 2. vacuity: the naive property is "proven" while its cover is unreachable -> proof means nothing
fpv_load axi4_fpv_top $files {COV_NAIVE VACUITY_DEMO}
fpv_clock_reset
prove -all
set a [get_property_info axi4_fpv_top.u_cov.a_vac_naive -list status]
set c [get_property_info axi4_fpv_top.u_cov.c_aw_hs -list status]
set ok [expr {[string match -nocase *proven* $a] && [string match -nocase *unreachable* $c]}]
set fh [open $RESDIR/cov_vacuity.status w]
puts $fh "# a_vac_naive=$a c_aw_hs=$c"
puts $fh [expr {$ok ? "PASS" : "FAIL"}]
close $fh
report -summary
# 3. same property without the bad assumption: it was never true
fpv_load axi4_fpv_top $files {COV_NAIVE}
fpv_clock_reset
fpv_prove
fpv_judge cov_naive_real {a_vac_naive}
# 4. tool coverage. VERSION- AND LICENCE-DEPENDENT ("help check_cov"). Does not change verdicts above.
if {[catch {
  clear -all
  check_cov -init -type all
  eval analyze -sv12 +incdir+fpv [concat $RTL $CORE $COV]
  elaborate -top axi4_fpv_top
  fpv_clock_reset
  fpv_prove
  check_cov -measure
  check_cov -report -force -file $RESDIR/coverage.report
} msg]} { puts "COVERAGE APP STEP NOT COMPLETED (adapt to your release): $msg" }
fpv_exit
