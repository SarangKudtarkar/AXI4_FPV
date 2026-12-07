// axi4_master_assumptions : ONLY assume properties (environment contract)
// axi4_protocol_sva       : ONLY assert properties (slave obligations)
// FPV_MAX_LEN bounds AxLEN (default 7 = 8 beats): an UNDER-approximation of AXI4 (256 beats).
`ifndef FPV_MAX_LEN
  `define FPV_MAX_LEN 7
`endif
module axi4_master_assumptions (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY;
  // VALID retention and payload stability
  am_aw_hold: assume property (disable iff (!ARESETn) AWVALID && !AWREADY |=> AWVALID && $stable(AWID) && $stable(AWADDR)
                               && $stable(AWLEN) && $stable(AWSIZE) && $stable(AWBURST));
  am_w_hold:  assume property (disable iff (!ARESETn) WVALID && !WREADY |=> WVALID && $stable(WDATA) && $stable(WSTRB) && $stable(WLAST));
  am_ar_hold: assume property (disable iff (!ARESETn) ARVALID && !ARREADY |=> ARVALID && $stable(ARID) && $stable(ARADDR)
                               && $stable(ARLEN) && $stable(ARSIZE) && $stable(ARBURST));
  am_reset_quiet: assume property (!ARESETn |-> !AWVALID && !WVALID && !ARVALID);
  // Legal bursts for THIS slave: INCR, 4-byte beats, aligned, no 4KB crossing
  am_aw_legal: assume property (AWVALID |-> AWBURST == 2'b01 && AWSIZE == 3'd2 && AWADDR[1:0] == 2'b00
                                && AWLEN <= 8'(`FPV_MAX_LEN) && (11'(AWADDR[11:2]) + 11'(AWLEN)) <= 11'h3FF);
  am_ar_legal: assume property (ARVALID |-> ARBURST == 2'b01 && ARSIZE == 3'd2 && ARADDR[1:0] == 2'b00
                                && ARLEN <= 8'(`FPV_MAX_LEN) && (11'(ARADDR[11:2]) + 11'(ARLEN)) <= 11'h3FF);
  // Legal write sequencing: W belongs to the AW presented/accepted; WLAST marks exactly beat AWLEN
  logic aw_held; logic [7:0] wbeat, len_q;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin aw_held <= 0; wbeat <= '0; len_q <= '0; end
    else begin
      if (aw_fire) begin aw_held <= 1; len_q <= AWLEN; wbeat <= w_fire ? 8'd1 : 8'd0; end
      else if (w_fire) wbeat <= wbeat + 8'd1;
      if (w_fire && WLAST) begin aw_held <= 0; wbeat <= '0; end
    end
  am_w_after_aw: assume property (WVALID |-> aw_held || AWVALID);
  am_wlast:      assume property (WVALID |-> (WLAST == (wbeat == (aw_held ? len_q : AWLEN))));
  // No assumption on BREADY/RREADY, addresses or data.
endmodule

module axi4_protocol_sva (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY, b_fire = BVALID && BREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  logic wr_open, rd_open;                    // accepted request, response not yet complete
  logic [3:0] awid_q, arid_q; logic [7:0] arlen_q, rbeat;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin wr_open <= 0; rd_open <= 0; awid_q <= '0; arid_q <= '0; arlen_q <= '0; rbeat <= '0; end
    else begin
      wr_open <= (wr_open || aw_fire) && !b_fire;
      rd_open <= (rd_open || ar_fire) && !(r_fire && RLAST);
      if (aw_fire) awid_q <= AWID;
      if (ar_fire) begin arid_q <= ARID; arlen_q <= ARLEN; rbeat <= '0; end else if (r_fire) rbeat <= rbeat + 8'd1;
    end
  // retention / stability
  a_bvalid_hold:  assert property (disable iff (!ARESETn) BVALID && !BREADY |=> BVALID && $stable(BRESP) && $stable(BID));
  a_rvalid_hold:  assert property (disable iff (!ARESETn) RVALID && !RREADY |=> RVALID && $stable(RDATA) && $stable(RRESP)
                                   && $stable(RID) && $stable(RLAST));
  // response needs its request
  a_b_requires_aw: assert property (disable iff (!ARESETn) BVALID |-> wr_open);
  a_r_requires_ar: assert property (disable iff (!ARESETn) RVALID |-> rd_open);
  // AXI4 framing and IDs
  a_bid_matches:   assert property (disable iff (!ARESETn) BVALID |-> BID == awid_q);
  a_rid_matches:   assert property (disable iff (!ARESETn) RVALID |-> RID == arid_q);
  a_rlast_correct: assert property (disable iff (!ARESETn) RVALID |-> (RLAST == (rbeat == arlen_q)));
  // design contract: single outstanding burst per direction
  a_aw_single: assert property (disable iff (!ARESETn) aw_fire |-> !wr_open);
  a_ar_single: assert property (disable iff (!ARESETn) ar_fire |-> !rd_open);
  // EXOKAY needs exclusive access, which is unsupported
  a_resp_legal: assert property (disable iff (!ARESETn) (!BVALID || BRESP != 2'b01) && (!RVALID || RRESP != 2'b01));
endmodule
