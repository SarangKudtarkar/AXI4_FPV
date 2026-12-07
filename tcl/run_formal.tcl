# Protocol + forward progress (one counter) + data integrity on the REFERENCE design.
source tcl/setup.tcl
set files [concat $RTL $CORE]
# 1. bounded progress; reset may strike at any time (mid_reset is free)
fpv_load axi4_fpv_top $files
fpv_clock_reset
fpv_prove
fpv_judge formal_all
# 2. liveness with MASTER fairness; no mid-run reset
fpv_load axi4_fpv_top $files {FPV_LIVENESS}
fpv_clock_reset
assume -name am_no_midreset {!mid_reset}
fpv_prove
fpv_judge fp_liveness
# 3. drop BREADY fairness: completion cannot be guaranteed -> a_live_b must fail
fpv_load axi4_fpv_top $files {FPV_LIVENESS FP_NO_BREADY_FAIRNESS}
fpv_clock_reset
assume -name am_no_midreset {!mid_reset}
fpv_prove
fpv_judge fp_no_fairness {a_live_b} {} 1
fpv_exit
