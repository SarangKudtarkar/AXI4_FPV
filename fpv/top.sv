// Formal harness. RESETn_tool goes to the proof tool; mid_reset is a FREE input so
// reset can strike with transactions outstanding. sym_addr is a free symbolic constant.
`ifndef FPV_BUG
  `define FPV_BUG 0
`endif
`ifndef FPV_NUM_REGS
  `define FPV_NUM_REGS 4
`endif
module axi4_fpv_top (
  input logic        ACLK, RESETn_tool, mid_reset,
  input logic [3:0]  AWID,  input logic [31:0] AWADDR, input logic [7:0] AWLEN,
  input logic [2:0]  AWSIZE, input logic [1:0] AWBURST, input logic AWVALID,
  input logic        WVALID, input logic [31:0] WDATA, input logic [3:0] WSTRB, input logic WLAST,
  input logic        BREADY,
  input logic [3:0]  ARID,  input logic [31:0] ARADDR, input logic [7:0] ARLEN,
  input logic [2:0]  ARSIZE, input logic [1:0] ARBURST, input logic ARVALID,
  input logic        RREADY,
  input logic [31:0] sym_addr
);
  wire ARESETn = RESETn_tool && !mid_reset;
  logic AWREADY, WREADY, BVALID, ARREADY, RVALID, RLAST;
  logic [1:0] BRESP, RRESP; logic [3:0] BID, RID; logic [31:0] RDATA;
  axi4_slave #(.NUM_REGS(`FPV_NUM_REGS), .BUG(`FPV_BUG)) u_dut (.*);
  axi4_master_assumptions u_env   (.*);
  axi4_protocol_sva       u_proto (.*);
endmodule
