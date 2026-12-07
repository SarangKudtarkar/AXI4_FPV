source tcl/setup.tcl
set f $SPUR
# ---- write interface
fpv_load sp_abstract_top $f;                 fpv_clock_reset; fpv_prove; fpv_judge sp1_abstract {a_bvalid_needs_both}
# inspect: visualize -violation -property sp_abstract_top.u_obs.a_bvalid_needs_both -new_window
fpv_load sp_replay_top $f;                   fpv_clock_reset; fpv_prove; fpv_judge sp2_replay
fpv_load sp_concrete_top $f;                 fpv_clock_reset; fpv_prove; fpv_judge sp3_concrete
fpv_load sp_check_top $f;                    fpv_clock_reset; fpv_prove; fpv_judge sp4_relation
fpv_load sp_abstract_top $f {SP_REFINED};    fpv_clock_reset; fpv_prove; fpv_judge sp5_refined
fpv_load sp_replay_top $f {SP_BUG=1};        fpv_clock_reset; fpv_prove; fpv_judge sp6_genuine {a_replay_no_bvalid}
# ---- read interface
fpv_load spr_abstract_top $f;                fpv_clock_reset; fpv_prove; fpv_judge sr1_abstract {a_rlast_exact}
fpv_load spr_check_top $f;                   fpv_clock_reset; fpv_prove; fpv_judge sr2_relation
fpv_load spr_abstract_top $f {SP_REFINED};   fpv_clock_reset; fpv_prove; fpv_judge sr3_refined
fpv_exit
