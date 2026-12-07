// ===== WRITE interface: "B only after BOTH AW and W(last)" =====
// Abstraction: only the NUMBER of accepted halves is remembered; READY and the commit
// instant are free -> over-approximation, a counterexample may be SPURIOUS.
module sp_abstract (
  input  logic ACLK, ARESETn, AWVALID, WVALID, BREADY, ready_aw, ready_w, go,
  output logic AWREADY, WREADY, BVALID, output logic [1:0] cnt
);
  assign AWREADY = ARESETn && !BVALID && ready_aw;
  assign WREADY  = ARESETn && !BVALID && ready_w;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY;
  wire [2:0] sum = 3'(cnt) + 3'(aw_fire) + 3'(w_fire);
  wire [1:0] nxt = (sum > 3'd2) ? 2'd2 : sum[1:0];
  wire commit = !BVALID && nxt != 2'd0 && go;               // which half? forgotten
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin cnt <= '0; BVALID <= 0; end
    else begin cnt <= commit ? 2'd0 : nxt; BVALID <= commit || (BVALID && !BREADY); end
endmodule
// Refinement: remember WHICH halves arrived.
module sp_refined (
  input  logic ACLK, ARESETn, AWVALID, WVALID, BREADY, ready_aw, ready_w, go,
  output logic AWREADY, WREADY, BVALID
);
  logic f_aw, f_w;
  assign AWREADY = ARESETn && !BVALID && ready_aw;
  assign WREADY  = ARESETn && !BVALID && ready_w;
  wire have_aw = f_aw || (AWVALID && AWREADY), have_w = f_w || (WVALID && WREADY);
  wire commit = !BVALID && have_aw && have_w && go;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin f_aw <= 0; f_w <= 0; BVALID <= 0; end
    else begin f_aw <= !commit && have_aw; f_w <= !commit && have_w; BVALID <= commit || (BVALID && !BREADY); end
endmodule
// Concrete write channel. SP_BUG=1 injects a GENUINE bug (response after AW only).
`ifndef SP_BUG
  `define SP_BUG 0
`endif
module sp_concrete #(parameter bit BUG = `SP_BUG) (
  input  logic ACLK, ARESETn, AWVALID, WVALID, BREADY,
  output logic AWREADY, WREADY, BVALID, aw_taken, w_taken, commit
);
  assign AWREADY = ARESETn && !aw_taken && !BVALID;
  assign WREADY  = ARESETn && !w_taken  && !BVALID;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY;
  wire have_aw = aw_taken || aw_fire, have_w = w_taken || w_fire;
  assign commit = !BVALID && have_aw && (have_w || BUG);
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin aw_taken <= 0; w_taken <= 0; BVALID <= 0; end
    else begin aw_taken <= !commit && have_aw; w_taken <= !commit && have_w; BVALID <= commit || (BVALID && !BREADY); end
endmodule
module sp_observer (input logic ACLK, ARESETn, aw_fire, w_fire, b_fire, BVALID);
  logic seen_aw, seen_w;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin seen_aw <= 0; seen_w <= 0; end
    else begin seen_aw <= !b_fire && (seen_aw || aw_fire); seen_w <= !b_fire && (seen_w || w_fire); end
  a_bvalid_needs_both: assert property (@(posedge ACLK) disable iff (!ARESETn) BVALID |-> seen_aw && seen_w);
  c_bvalid:            cover  property (@(posedge ACLK) disable iff (!ARESETn) b_fire);
endmodule
module sp_abstract_top (input logic ACLK, RESETn_tool, AWVALID, WVALID, BREADY, ready_aw, ready_w, go);
  wire ARESETn = RESETn_tool; logic AWREADY, WREADY, BVALID;
`ifdef SP_REFINED
  sp_refined u_a (.*);
`else
  logic [1:0] cnt; sp_abstract u_a (.*);
`endif
  sp_observer u_obs (.ACLK, .ARESETn, .aw_fire(AWVALID && AWREADY), .w_fire(WVALID && WREADY), .b_fire(BVALID && BREADY), .BVALID);
endmodule
module sp_concrete_top (input logic ACLK, RESETn_tool, AWVALID, WVALID, BREADY);
  wire ARESETn = RESETn_tool; logic AWREADY, WREADY, BVALID, aw_taken, w_taken, commit;
  sp_concrete u_c (.*);
  sp_observer u_obs (.ACLK, .ARESETn, .aw_fire(AWVALID && AWREADY), .w_fire(WVALID && WREADY), .b_fire(BVALID && BREADY), .BVALID);
endmodule
// Simulation relation: both abstractions can follow every concrete step when their free
// inputs are taken from the concrete signals (this is what makes them over-approximations).
module sp_check_top (input logic ACLK, RESETn_tool, AWVALID, WVALID, BREADY);
  default clocking @(posedge ACLK); endclocking
  wire ARESETn = RESETn_tool; logic AWREADY, WREADY, BVALID, aw_taken, w_taken, commit;
  sp_concrete u_c (.*);
  logic a_awr, a_wr, a_bv, r_awr, r_wr, r_bv; logic [1:0] a_cnt;
  sp_abstract u_a (.ACLK, .ARESETn, .AWVALID, .WVALID, .BREADY, .ready_aw(AWREADY), .ready_w(WREADY), .go(commit),
                   .AWREADY(a_awr), .WREADY(a_wr), .BVALID(a_bv), .cnt(a_cnt));
  sp_refined  u_r (.ACLK, .ARESETn, .AWVALID, .WVALID, .BREADY, .ready_aw(AWREADY), .ready_w(WREADY), .go(commit),
                   .AWREADY(r_awr), .WREADY(r_wr), .BVALID(r_bv));
  a_sim_abs_outputs: assert property (disable iff (!ARESETn) a_awr == AWREADY && a_wr == WREADY && a_bv == BVALID);
  a_sim_abs_state:   assert property (disable iff (!ARESETn) a_cnt == 2'(aw_taken) + 2'(w_taken));
  a_sim_ref_outputs: assert property (disable iff (!ARESETn) r_awr == AWREADY && r_wr == WREADY && r_bv == BVALID);
  a_sim_ref_state:   assert property (disable iff (!ARESETn) u_r.f_aw == aw_taken && u_r.f_w == w_taken);
endmodule
// Replay of the abstract counterexample (one AW, never any W) on the concrete model.
module sp_replay_top (input logic ACLK, RESETn_tool);
  default clocking @(posedge ACLK); endclocking
  wire ARESETn = RESETn_tool; logic [3:0] step;
  always_ff @(posedge ACLK or negedge ARESETn) if (!ARESETn) step <= '0; else if (step != 4'hF) step <= step + 4'd1;
  wire AWVALID = (step == 4'd1), WVALID = 1'b0, BREADY = 1'b0;
  logic AWREADY, WREADY, BVALID, aw_taken, w_taken, commit;
  sp_concrete u_c (.*);
  a_replay_no_bvalid:   assert property (disable iff (!ARESETn) !BVALID);
  c_replay_aw_accepted: cover  property (disable iff (!ARESETn) AWVALID && AWREADY);
  c_replay_end:         cover  property (disable iff (!ARESETn) step == 4'hF);
endmodule

// ===== READ interface: "RLAST exactly on beat ARLEN" =====
// Abstraction: the beat counter is forgotten and RLAST is a FREE input -> spurious CEX.
module spr_abstract (input logic ACLK, ARESETn, ARVALID, RREADY, rlast_free,
                     output logic ARREADY, RVALID, RLAST);
  assign ARREADY = ARESETn && !RVALID;
  assign RLAST   = rlast_free;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) RVALID <= 0; else RVALID <= (ARVALID && ARREADY) || (RVALID && !(RREADY && RLAST));
endmodule
// Refinement: add the beat counter and the length register.
module spr_refined (input logic ACLK, ARESETn, ARVALID, RREADY, input logic [7:0] ARLEN,
                    output logic ARREADY, RVALID, RLAST);
  logic [7:0] len_q, beat;
  assign ARREADY = ARESETn && !RVALID;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin RVALID <= 0; RLAST <= 0; beat <= '0; len_q <= '0; end
    else if (ar_fire) begin RVALID <= 1; len_q <= ARLEN; beat <= '0; RLAST <= (ARLEN == 8'd0); end
    else if (r_fire) begin
      if (RLAST) RVALID <= 0; else begin beat <= beat + 8'd1; RLAST <= (beat + 8'd1 == len_q); end
    end
endmodule
// Concrete read channel: refined behaviour plus a payload address register.
module spr_concrete (input logic ACLK, ARESETn, ARVALID, RREADY, input logic [7:0] ARLEN, input logic [7:0] ARADDR,
                     output logic ARREADY, RVALID, RLAST, output logic [7:0] addr_q);
  logic [7:0] len_q, beat;
  assign ARREADY = ARESETn && !RVALID;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin RVALID <= 0; RLAST <= 0; beat <= '0; len_q <= '0; addr_q <= '0; end
    else if (ar_fire) begin RVALID <= 1; len_q <= ARLEN; beat <= '0; addr_q <= ARADDR; RLAST <= (ARLEN == 8'd0); end
    else if (r_fire) begin
      if (RLAST) RVALID <= 0; else begin beat <= beat + 8'd1; addr_q <= addr_q + 8'd4; RLAST <= (beat + 8'd1 == len_q); end
    end
endmodule
module spr_observer (input logic ACLK, ARESETn, ar_fire, r_fire, RVALID, RLAST, input logic [7:0] ARLEN);
  logic [7:0] alen_q, rbeat;
  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin alen_q <= '0; rbeat <= '0; end
    else if (ar_fire) begin alen_q <= ARLEN; rbeat <= '0; end
    else if (r_fire) rbeat <= rbeat + 8'd1;
  a_rlast_exact: assert property (@(posedge ACLK) disable iff (!ARESETn) RVALID |-> RLAST == (rbeat == alen_q));
  c_rlast_seen:  cover  property (@(posedge ACLK) disable iff (!ARESETn) r_fire && RLAST);
endmodule
module spr_abstract_top (input logic ACLK, RESETn_tool, ARVALID, RREADY, rlast_free, input logic [7:0] ARLEN);
  default clocking @(posedge ACLK); endclocking
  wire ARESETn = RESETn_tool; logic ARREADY, RVALID, RLAST;
  am_len: assume property (ARLEN <= 8'd3);
`ifdef SP_REFINED
  spr_refined u_a (.*);
`else
  spr_abstract u_a (.*);
`endif
  spr_observer u_obs (.ACLK, .ARESETn, .ar_fire(ARVALID && ARREADY), .r_fire(RVALID && RREADY), .RVALID, .RLAST, .ARLEN);
endmodule
module spr_check_top (input logic ACLK, RESETn_tool, ARVALID, RREADY, input logic [7:0] ARLEN, ARADDR);
  default clocking @(posedge ACLK); endclocking
  wire ARESETn = RESETn_tool; logic ARREADY, RVALID, RLAST; logic [7:0] addr_q;
  am_len: assume property (ARLEN <= 8'd3);
  spr_concrete u_c (.*);
  logic a_arr, a_rv, a_rl, r_arr, r_rv, r_rl;
  spr_abstract u_a (.ACLK, .ARESETn, .ARVALID, .RREADY, .rlast_free(RLAST), .ARREADY(a_arr), .RVALID(a_rv), .RLAST(a_rl));
  spr_refined  u_r (.ACLK, .ARESETn, .ARVALID, .RREADY, .ARLEN, .ARREADY(r_arr), .RVALID(r_rv), .RLAST(r_rl));
  a_sim_abs: assert property (disable iff (!ARESETn) a_arr == ARREADY && a_rv == RVALID && a_rl == RLAST);
  a_sim_ref: assert property (disable iff (!ARESETn) r_arr == ARREADY && r_rv == RVALID && r_rl == RLAST);
endmodule
