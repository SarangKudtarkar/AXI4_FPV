# BUG=1: write burst address does not increment. Property labels expected to FAIL:
#   a_sym_rdata (a later beat's data is lost)   a_di_bresp (burst past the last register looks fine)
source tcl/setup.tcl
fpv_load axi4_fpv_top [concat $RTL $CORE] {FPV_BUG=1}
fpv_clock_reset
fpv_prove
fpv_judge bug1_stuck_addr {a_sym_rdata a_di_bresp} {} 1
# inspect: visualize -violation -property axi4_fpv_top.u_di.a_sym_rdata -new_window
fpv_exit
