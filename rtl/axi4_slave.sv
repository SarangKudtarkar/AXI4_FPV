// Minimal AXI4 slave: INCR bursts only, 4-byte beats (AxSIZE=2), IDs echoed on BID/RID,
// byte strobes, SLVERR for any beat whose word index >= NUM_REGS.
// SINGLE OUTSTANDING write burst and read burst. W beats are taken only after AW.
// A master must obey: AxSIZE=2, AxBURST=INCR, aligned address, no 4KB crossing.
// BUG selects an injected fault (0 = reference design):
//   BUG=1 : write burst address does NOT increment (every beat lands on the first word)
module axi4_slave #(
  parameter int unsigned NUM_REGS = 4,
  parameter int BUG = 0
) (
  input  logic        ACLK, ARESETn,
  input  logic [3:0]  AWID,  input logic [31:0] AWADDR, input logic [7:0] AWLEN,
  input  logic [2:0]  AWSIZE, input logic [1:0] AWBURST, input logic AWVALID, output logic AWREADY,
  input  logic        WVALID, output logic WREADY, input logic [31:0] WDATA, input logic [3:0] WSTRB, input logic WLAST,
  output logic [3:0]  BID, output logic [1:0] BRESP, output logic BVALID, input logic BREADY,
  input  logic [3:0]  ARID,  input logic [31:0] ARADDR, input logic [7:0] ARLEN,
  input  logic [2:0]  ARSIZE, input logic [1:0] ARBURST, input logic ARVALID, output logic ARREADY,
  output logic [3:0]  RID, output logic [31:0] RDATA, output logic [1:0] RRESP, output logic RLAST,
  output logic        RVALID, input logic RREADY
);
  localparam int unsigned IW = (NUM_REGS > 1) ? $clog2(NUM_REGS) : 1;
  localparam logic [1:0] OKAY = 2'b00, SLVERR = 2'b10;
  logic [31:0] regs [NUM_REGS];

  // ---------------- write side
  logic        aw_pend, wr_err;
  logic [31:0] addr_q;                       // address of the NEXT write beat
  logic [3:0]  bid_q;
  assign AWREADY = ARESETn && !aw_pend && !BVALID;
  assign WREADY  = ARESETn && aw_pend  && !BVALID;
  assign BID     = bid_q;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY, b_fire = BVALID && BREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;
  wire wr_hit  = addr_q[31:2] < 30'(NUM_REGS);
  wire [IW-1:0] wr_idx = addr_q[2 +: IW];

  always_ff @(posedge ACLK or negedge ARESETn) begin
    if (!ARESETn) begin
      aw_pend <= 0; wr_err <= 0; addr_q <= '0; bid_q <= '0; BVALID <= 0; BRESP <= OKAY;
      for (int r = 0; r < NUM_REGS; r++) regs[r] <= '0;
    end else begin
      if (aw_fire) begin aw_pend <= 1; bid_q <= AWID; addr_q <= AWADDR; wr_err <= 0; end
      if (w_fire) begin
        if (BUG != 1) addr_q <= addr_q + 32'd4;            // BUG=1: address stuck
        wr_err <= wr_err || !wr_hit;
        if (wr_hit) for (int b = 0; b < 4; b++) if (WSTRB[b]) regs[wr_idx][b*8 +: 8] <= WDATA[b*8 +: 8];
      end
      if (w_fire && WLAST) begin
        aw_pend <= 0; BVALID <= 1; BRESP <= (wr_err || !wr_hit) ? SLVERR : OKAY;
      end else if (b_fire) BVALID <= 0;
    end
  end

  // ---------------- read side (beat 0 sampled on the AR edge, later beats on the accepting edge)
  logic        rd_busy;
  logic [31:0] raddr_q;
  logic [7:0]  rlen_q, rcnt;
  logic [3:0]  rid_q;
  assign ARREADY = ARESETn && !rd_busy;
  assign RID     = rid_q;
  wire [31:0] rd_addr = ar_fire ? ARADDR : raddr_q;
  wire        rd_hit  = rd_addr[31:2] < 30'(NUM_REGS);
  wire [IW-1:0] rd_idx = rd_addr[2 +: IW];
  wire [31:0] rd_data = rd_hit ? regs[rd_idx] : 32'h0;     // old value on a same-edge write

  always_ff @(posedge ACLK or negedge ARESETn) begin
    if (!ARESETn) begin
      rd_busy <= 0; raddr_q <= '0; rlen_q <= '0; rcnt <= '0; rid_q <= '0;
      RVALID <= 0; RDATA <= '0; RRESP <= OKAY; RLAST <= 0;
    end else if (ar_fire) begin
      rd_busy <= 1; rid_q <= ARID; rlen_q <= ARLEN; rcnt <= '0; RVALID <= 1;
      RDATA <= rd_data; RRESP <= rd_hit ? OKAY : SLVERR; RLAST <= (ARLEN == 8'd0); raddr_q <= ARADDR + 32'd4;
    end else if (r_fire && !RLAST) begin
      RDATA <= rd_data; RRESP <= rd_hit ? OKAY : SLVERR; rcnt <= rcnt + 8'd1;
      RLAST <= (rcnt + 8'd1 == rlen_q); raddr_q <= raddr_q + 32'd4;
    end else if (r_fire) begin RVALID <= 0; rd_busy <= 0; end
  end
endmodule
