// Independent reference model for the register at the symbolic address sym_addr.
// It observes ONLY master payloads and handshakes; never RDATA, RLAST, BRESP, BID or DUT state.
module axi4_ref_model (
  input  logic ACLK, ARESETn, aw_fire, w_fire, ar_fire, r_fire,
  input  logic [31:0] AWADDR, WDATA, ARADDR, sym_addr,
  input  logic [3:0] WSTRB, input logic WLAST, input logic [7:0] ARLEN,
  output logic [31:0] ref_data, exp_rdata, output logic [3:0] exp_known, output logic chk_read, sel_commit
);
  logic aw_have; logic [31:0] wa_q, ra_q; logic [7:0] rcnt, rlen_q; logic [3:0] known; logic [31:0] exp_next;
  wire [31:0] c_addr = aw_have ? wa_q : AWADDR;
  assign sel_commit = w_fire && c_addr[31:2] == sym_addr[31:2];
  always_comb begin
    exp_next = ref_data;
    if (sel_commit) for (int i = 0; i < 4; i++) if (WSTRB[i]) exp_next[i*8 +: 8] = WDATA[i*8 +: 8];
  end
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin
      aw_have <= 0; wa_q <= '0; ra_q <= '0; rcnt <= '0; rlen_q <= '0; ref_data <= '0; known <= '0;
      exp_rdata <= '0; exp_known <= '0; chk_read <= 0;
    end else begin
      if (aw_fire) begin aw_have <= 1; wa_q <= w_fire ? AWADDR + 32'd4 : AWADDR; end
      else if (w_fire) wa_q <= wa_q + 32'd4;
      if (w_fire && WLAST) aw_have <= 0;
      ref_data <= exp_next;
      if (sel_commit) known <= known | WSTRB;
      if (ar_fire) begin
        rlen_q <= ARLEN; rcnt <= '0; ra_q <= ARADDR + 32'd4;
        chk_read <= ARADDR[31:2] == sym_addr[31:2]; exp_rdata <= ref_data; exp_known <= known;
      end else if (r_fire) begin
        if (rcnt != rlen_q) begin
          rcnt <= rcnt + 8'd1; ra_q <= ra_q + 32'd4;
          chk_read <= ra_q[31:2] == sym_addr[31:2]; exp_rdata <= ref_data; exp_known <= known;
        end else chk_read <= 0;
      end
    end
endmodule

`ifndef FPV_NUM_REGS
  `define FPV_NUM_REGS 4
`endif
module data_integrity (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  localparam int unsigned NUM_REGS = `FPV_NUM_REGS;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;

  // symbolic constant: any legal word address, fixed for the whole trace
  am_sym_stable: assume property (1'b1 |=> $stable(sym_addr));
  am_sym_legal:  assume property (sym_addr[1:0] == 2'b00 && sym_addr[31:2] < 30'(NUM_REGS));

  // ============ WRITE interface: ID echo, response code, burst address tracking ============
  logic        aw_have, wr_ok, wr_acc_ok; logic [31:0] wa_q; logic [3:0] awid_q;
  wire [31:0] c_addr = aw_have ? wa_q : AWADDR;
  wire        c_ok   = c_addr[31:2] < 30'(NUM_REGS);
  wire        acc_ok = aw_have ? wr_acc_ok : 1'b1;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin aw_have <= 0; wr_ok <= 0; wr_acc_ok <= 1; wa_q <= '0; awid_q <= '0; end
    else begin
      if (aw_fire) begin aw_have <= 1; wr_acc_ok <= 1; awid_q <= AWID; wa_q <= w_fire ? AWADDR + 32'd4 : AWADDR; end
      else if (w_fire) wa_q <= wa_q + 32'd4;
      if (w_fire) wr_acc_ok <= acc_ok && c_ok;
      if (w_fire && WLAST) begin aw_have <= 0; wr_ok <= acc_ok && c_ok; end
    end
  a_di_bid:   assert property (disable iff (!ARESETn) BVALID |-> BID == awid_q);
  a_di_bresp: assert property (disable iff (!ARESETn) BVALID |-> BRESP == (wr_ok ? 2'b00 : 2'b10));

  // ============ READ interface: ID echo, response code, zero data on error, symbolic data ============
  logic        rd_ok; logic [31:0] ra_q; logic [7:0] rcnt, rlen_q; logic [3:0] arid_q;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin rd_ok <= 0; ra_q <= '0; rcnt <= '0; rlen_q <= '0; arid_q <= '0; end
    else if (ar_fire) begin arid_q <= ARID; rd_ok <= ARADDR[31:2] < 30'(NUM_REGS); ra_q <= ARADDR + 32'd4; rlen_q <= ARLEN; rcnt <= '0; end
    else if (r_fire && rcnt != rlen_q) begin rd_ok <= ra_q[31:2] < 30'(NUM_REGS); ra_q <= ra_q + 32'd4; rcnt <= rcnt + 8'd1; end
  a_di_rid:    assert property (disable iff (!ARESETn) RVALID |-> RID == arid_q);
  a_di_rresp:  assert property (disable iff (!ARESETn) RVALID |-> RRESP == (rd_ok ? 2'b00 : 2'b10));
  a_di_rzero:  assert property (disable iff (!ARESETn) RVALID && !rd_ok |-> RDATA == 32'h0);

  logic [31:0] ref_data, exp_rdata; logic [3:0] exp_known; logic chk_read, sel_commit;
  axi4_ref_model u_ref (.aw_fire(aw_fire), .w_fire(w_fire), .ar_fire(ar_fire), .r_fire(r_fire), .*);
  // WRITE data integrity is observed through the read interface: whatever a write beat
  // (any beat of any burst, any strobe) stored at sym_addr must come back on a read beat.
  a_sym_rdata: assert property (disable iff (!ARESETn) RVALID && chk_read |-> RDATA == exp_rdata);
  a_sym_rresp: assert property (disable iff (!ARESETn) RVALID && chk_read |-> RRESP == 2'b00);
endmodule
bind axi4_fpv_top data_integrity u_di (.*);
