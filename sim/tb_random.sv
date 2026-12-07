// Random legal-master SIMULATION: only checks that the checkers compile, stay quiet on the
// reference and fire on the injected bug. NOT formal verification; proves nothing.
module tb_random;
  logic ACLK = 0, RESETn_tool = 1, mid_reset = 0;
  logic [3:0]  AWID = 0, ARID = 0;
  logic [31:0] AWADDR = 0, WDATA = 0, ARADDR = 0, sym_addr = 0;
  logic [7:0]  AWLEN = 0, ARLEN = 0;
  logic [2:0]  AWSIZE = 3'd2, ARSIZE = 3'd2;
  logic [1:0]  AWBURST = 2'b01, ARBURST = 2'b01;
  logic        AWVALID = 0, WVALID = 0, WLAST = 0, BREADY = 0, ARVALID = 0, RREADY = 0;
  logic [3:0]  WSTRB = 0;
  axi4_fpv_top top (.*);
  always #5 ACLK = ~ACLK;
  bit aw_done, w_done, wl_done, ar_done;
  always @(posedge ACLK) begin
    aw_done <= AWVALID && top.AWREADY; w_done <= WVALID && top.WREADY;
    wl_done <= WVALID && top.WREADY && WLAST; ar_done <= ARVALID && top.ARREADY;
  end
  function automatic logic [31:0] raddr();
    int k = $urandom_range(0, 11);
    if (k < 8) return 32'(k % 4) * 4;
    if (k == 8) return 32'h10;
    if (k == 9) return 32'h14;
    if (k == 10) return 32'h100;
    return sym_addr;
  endfunction
  function automatic logic [31:0] rdata();
    int k = $urandom_range(0, 5);
    if (k == 0) return 32'h0;
    if (k == 1) return 32'hFFFF_FFFF;
    return $urandom();
  endfunction
  int cycles = 40000, seed_sym = 0, bp = 0, wbeat = 0, wlen = 0, nlen = 0;
  bit wopen = 0, nq = 0;
  initial begin
    void'($value$plusargs("SYM=%d", seed_sym));
    sym_addr = 32'(seed_sym % 4) * 4;
    #1 RESETn_tool = 0;
    repeat (4) @(negedge ACLK);
    RESETn_tool = 1;
    for (int c = 0; c < cycles; c++) begin
      @(negedge ACLK);
      if (c % 64 == 0) bp = $urandom_range(0, 2);
      mid_reset = ($urandom_range(0, 199) == 0);
      if (mid_reset) begin AWVALID = 0; WVALID = 0; ARVALID = 0; wopen = 0; nq = 0; wbeat = 0; end
      else begin
        if (w_done) begin
          if (!wl_done) wbeat++;
          else if (nq) begin wopen = 1; wlen = nlen; wbeat = 0; nq = 0; end
          else begin wopen = 0; wbeat = 0; end
        end
        if (aw_done) AWVALID = 0;
        if (!AWVALID && !nq && $urandom_range(0, 2) == 0) begin
          AWVALID = 1; AWADDR = raddr(); AWLEN = 8'($urandom_range(0, 3));
          if (!wopen) begin wlen = int'(AWLEN); wopen = 1; wbeat = 0; end
          else begin nlen = int'(AWLEN); nq = 1; end
        end
        if (!AWVALID) AWID = 4'($urandom());
        if (!WVALID || w_done) begin
          WVALID = wopen && ($urandom_range(0, 2) != 0);
          WDATA = rdata(); WSTRB = 4'($urandom_range(0, 15)); WLAST = (wbeat == wlen);
        end
        if (ar_done) ARVALID = 0;
        if (!ARVALID && $urandom_range(0, 2) == 0) begin ARVALID = 1; ARADDR = raddr(); ARLEN = 8'($urandom_range(0, 3)); end
        if (!ARVALID) ARID = 4'($urandom());
      end
      BREADY = (bp == 0) ? ($urandom_range(0, 15) == 0) : ($urandom_range(0, bp) != 0);
      RREADY = (bp == 1) ? ($urandom_range(0, 15) == 0) : ($urandom_range(0, 1) != 0);
    end
    $display("SIM_DONE");
    $finish;
  end
endmodule
