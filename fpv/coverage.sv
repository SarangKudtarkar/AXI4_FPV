// Cover points on the reference design: every one must be reachable (a proof is only
// worth something if the stimulus that makes the assertions bite is possible).
// COV_NAIVE adds a naive property; VACUITY_DEMO adds an over-constraint that makes it pass vacuously.
module axi4_coverage (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY, b_fire = BVALID && BREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  c_aw_hs:          cover property (disable iff (!ARESETn) aw_fire);
  c_wr_multibeat:   cover property (disable iff (!ARESETn) w_fire && !WLAST);
  c_wr_ok:          cover property (disable iff (!ARESETn) b_fire && BRESP == 2'b00);
  c_b_stall:        cover property (disable iff (!ARESETn) BVALID && !BREADY);
  c_wr_slverr:      cover property (disable iff (!ARESETn) b_fire && BRESP == 2'b10);
  c_w_before_aw:    cover property (disable iff (!ARESETn) WVALID && !WREADY);
  c_rd_multibeat:   cover property (disable iff (!ARESETn) r_fire && !RLAST);
  c_r_stall_mid:    cover property (disable iff (!ARESETn) RVALID && !RREADY && !RLAST);
  c_rd_slverr:      cover property (disable iff (!ARESETn) r_fire && RRESP == 2'b10);
  c_rw_overlap:     cover property (disable iff (!ARESETn) BVALID && RVALID);
  logic sym_hit; assign sym_hit = RVALID && RLAST && RDATA != 32'h0 && ARADDR[31:2] == sym_addr[31:2] && ARVALID;
  c_sym_readback:   cover property (disable iff (!ARESETn) sym_hit);
`ifdef COV_NAIVE
  a_vac_naive: assert property (disable iff (!ARESETn) aw_fire |-> ##1 BVALID);   // false for a real slave
`endif
`ifdef VACUITY_DEMO
  am_vac_noaw: assume property (!AWVALID);                                        // the "bad assumption"
`endif
endmodule
bind axi4_fpv_top axi4_coverage u_cov (.*);
