// ONE counter module (fp_counter) drives every forward-progress property.
//   wr_acc / b_done : write bursts accepted (AW) / completed (B)      free-running mod 2^CW
//   ar_acc / r_done : read bursts accepted (AR) / completed (last R)  free-running mod 2^CW
//   wr_pend         : WLAST beat accepted, B handshake not yet done
//   wr_owed/rd_owed : response owed since the request cycle (WLAST beat / AR accepted), VALID not yet seen
//   wr_wait/rd_wait : cycles since the request cycle with VALID still low (saturating)
`ifndef FP_MAX_LAT
  `define FP_MAX_LAT 2
`endif
module fp_counter #(parameter int unsigned CW = 4) (
  input  logic ACLK, ARESETn, aw_fire, w_last_fire, b_fire, ar_fire, r_last_fire, bvalid, rvalid,
  output logic [CW-1:0] wr_acc, b_done, ar_acc, r_done,
  output logic wr_pend, wr_open, rd_open, wr_owed_c, rd_owed_c,
  output logic [3:0] wr_wait, rd_wait
);
  assign wr_open = (wr_acc != b_done);
  assign rd_open = (ar_acc != r_done);
  logic wr_owed, rd_owed;
  // combinational: true in the REQUEST cycle itself (VALID is still low there), then until VALID
  assign wr_owed_c = w_last_fire || wr_owed;
  assign rd_owed_c = ar_fire     || rd_owed;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin wr_acc <= '0; b_done <= '0; ar_acc <= '0; r_done <= '0; wr_pend <= 0; wr_owed <= 0; rd_owed <= 0; wr_wait <= '0; rd_wait <= '0; end
    else begin
      wr_acc <= wr_acc + CW'(aw_fire);   b_done <= b_done + CW'(b_fire);
      ar_acc <= ar_acc + CW'(ar_fire);   r_done <= r_done + CW'(r_last_fire);
      wr_pend <= (wr_pend || w_last_fire) && !b_fire;
      wr_owed <= wr_owed_c && !bvalid;
      rd_owed <= rd_owed_c && !rvalid;
      wr_wait <= (wr_owed_c && !bvalid) ? ((wr_wait == 4'hF) ? wr_wait : wr_wait + 4'd1) : '0;
      rd_wait <= (rd_owed_c && !rvalid) ? ((rd_wait == 4'hF) ? rd_wait : rd_wait + 4'd1) : '0;
    end
endmodule

module fp_properties (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  localparam logic [3:0] MAX_LAT = `FP_MAX_LAT;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY, b_fire = BVALID && BREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  logic [3:0] wr_acc, b_done, ar_acc, r_done, wr_wait, rd_wait;
  logic wr_pend, wr_open, rd_open, wr_owed_c, rd_owed_c;
  fp_counter u_cnt (.*, .w_last_fire(w_fire && WLAST), .r_last_fire(r_fire && RLAST), .bvalid(BVALID), .rvalid(RVALID));

  // BOUNDED progress (safety): response VALID within MAX_LAT cycles of the request cycle
  // (WLAST beat accepted / AR accepted). The antecedent is true in the request cycle, so it is
  // reachable (checked by the covers below); the good slave answers after 1 cycle.
  a_wr_bounded: assert property (disable iff (!ARESETn) wr_owed_c && !BVALID |-> wr_wait < MAX_LAT);
  a_rd_bounded: assert property (disable iff (!ARESETn) rd_owed_c && !RVALID |-> rd_wait < MAX_LAT);
  // vacuity guards: the antecedents above must be reachable
  c_fp_wr_bound_ante: cover property (disable iff (!ARESETn) wr_owed_c && !BVALID);
  c_fp_rd_bound_ante: cover property (disable iff (!ARESETn) rd_owed_c && !RVALID);
  // no premature / duplicate / lost response (conservation between counters)
  a_b_needs_burst: assert property (disable iff (!ARESETn) BVALID |-> wr_pend);
  a_no_dup_b:      assert property (disable iff (!ARESETn) b_fire |=> !BVALID);
  a_no_dup_r:      assert property (disable iff (!ARESETn) r_fire && RLAST |=> !RVALID);
  a_wr_conserve:   assert property (disable iff (!ARESETn) wr_open <= 1'b1 && (wr_acc - b_done) <= 4'd1);
  a_rd_conserve:   assert property (disable iff (!ARESETn) (ar_acc - r_done) <= 4'd1);
  // an idle slave never withholds READY (acceptance progress)
  a_aw_ready_idle: assert property (disable iff (!ARESETn) !wr_open && !BVALID |-> AWREADY);
  a_ar_ready_idle: assert property (disable iff (!ARESETn) !rd_open |-> ARREADY);
`ifdef FPV_LIVENESS
  // UNBOUNDED progress. Fairness constrains only the MASTER (and never the slave).
 `ifndef FP_NO_BREADY_FAIRNESS
  am_fair_bready: assume property (disable iff (!ARESETn) BVALID |-> s_eventually BREADY);
 `endif
  am_fair_rready: assume property (disable iff (!ARESETn) RVALID |-> s_eventually RREADY);
  am_fair_wdata:  assume property (disable iff (!ARESETn) wr_open && !wr_pend |-> s_eventually WVALID);
  a_live_b:         assert property (disable iff (!ARESETn) wr_open |-> s_eventually b_fire);
  a_live_r:         assert property (disable iff (!ARESETn) rd_open |-> s_eventually (r_fire && RLAST));
  a_live_aw_accept: assert property (disable iff (!ARESETn) AWVALID |-> s_eventually AWREADY);
  a_live_ar_accept: assert property (disable iff (!ARESETn) ARVALID |-> s_eventually ARREADY);
`endif
endmodule
bind axi4_fpv_top fp_properties u_fp (.*);
