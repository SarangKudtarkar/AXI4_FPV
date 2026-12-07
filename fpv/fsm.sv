// Channel FSMs of the AXI4 slave, tracked from HANDSHAKES ONLY (never from DUT internals),
// so the same checker applies to any slave that follows this single-outstanding contract.
//   WRITE: W_IDLE --aw_fire--> W_DATA --(w_fire & WLAST)--> W_RESP --b_fire--> W_IDLE
//   READ : R_IDLE --ar_fire--> R_DATA --(r_fire & RLAST)--> R_IDLE
// Output obligations per state are asserted; every state and transition is covered.
module axi4_fsm_checker (
`include "axi4_ports.svh"
);
  default clocking @(posedge ACLK); endclocking
  typedef enum logic [1:0] {W_IDLE = 2'd0, W_DATA = 2'd1, W_RESP = 2'd2} wr_state_t;
  typedef enum logic       {R_IDLE = 1'b0, R_DATA = 1'b1}                rd_state_t;
  wr_state_t wr_state; rd_state_t rd_state;
  wire aw_fire = AWVALID && AWREADY, w_fire = WVALID && WREADY, b_fire = BVALID && BREADY;
  wire ar_fire = ARVALID && ARREADY, r_fire = RVALID && RREADY;

  always_ff @(posedge ACLK or negedge ARESETn)
    if (!ARESETn) begin wr_state <= W_IDLE; rd_state <= R_IDLE; end
    else begin
      case (wr_state)
        W_IDLE: if (aw_fire)            wr_state <= W_DATA;
        W_DATA: if (w_fire && WLAST)    wr_state <= W_RESP;
        W_RESP: if (b_fire)             wr_state <= W_IDLE;
        default: wr_state <= W_IDLE;
      endcase
      case (rd_state)
        R_IDLE: if (ar_fire)            rd_state <= R_DATA;
        R_DATA: if (r_fire && RLAST)    rd_state <= R_IDLE;
      endcase
    end

  // ---- write FSM: what the slave may do in each state
  a_fsm_wr_legal:    assert property (disable iff (!ARESETn) wr_state inside {W_IDLE, W_DATA, W_RESP});
  a_fsm_aw_only_idle: assert property (disable iff (!ARESETn) aw_fire |-> wr_state == W_IDLE);
  a_fsm_w_only_data:  assert property (disable iff (!ARESETn) w_fire  |-> wr_state == W_DATA);
  a_fsm_b_iff_resp:   assert property (disable iff (!ARESETn) BVALID == (wr_state == W_RESP));
  a_fsm_idle_ready:   assert property (disable iff (!ARESETn) wr_state == W_IDLE |-> AWREADY && !WREADY);
  a_fsm_data_ready:   assert property (disable iff (!ARESETn) wr_state == W_DATA |-> WREADY && !AWREADY);
  a_fsm_resp_noready: assert property (disable iff (!ARESETn) wr_state == W_RESP |-> !AWREADY && !WREADY);
  // ---- read FSM
  a_fsm_ar_only_idle: assert property (disable iff (!ARESETn) ar_fire |-> rd_state == R_IDLE);
  a_fsm_r_iff_data:   assert property (disable iff (!ARESETn) RVALID == (rd_state == R_DATA));
  a_fsm_ar_ready:     assert property (disable iff (!ARESETn) ARREADY == (rd_state == R_IDLE));
  // ---- the two FSMs are independent: a read never blocks a write and vice versa
  c_fsm_wr_idle:   cover property (disable iff (!ARESETn) wr_state == W_IDLE);
  c_fsm_wr_data:   cover property (disable iff (!ARESETn) wr_state == W_DATA);
  c_fsm_wr_resp:   cover property (disable iff (!ARESETn) wr_state == W_RESP);
  c_fsm_wr_t_id:   cover property (disable iff (!ARESETn) wr_state == W_IDLE && aw_fire);
  c_fsm_wr_t_dr:   cover property (disable iff (!ARESETn) wr_state == W_DATA && w_fire && WLAST);
  c_fsm_wr_t_ri:   cover property (disable iff (!ARESETn) wr_state == W_RESP && b_fire);
  c_fsm_wr_stay_d: cover property (disable iff (!ARESETn) wr_state == W_DATA && !(w_fire && WLAST));
  c_fsm_wr_stay_r: cover property (disable iff (!ARESETn) wr_state == W_RESP && !BREADY);
  c_fsm_rd_data:   cover property (disable iff (!ARESETn) rd_state == R_DATA);
  c_fsm_rd_t_id:   cover property (disable iff (!ARESETn) rd_state == R_IDLE && ar_fire);
  c_fsm_rd_t_di:   cover property (disable iff (!ARESETn) rd_state == R_DATA && r_fire && RLAST);
  c_fsm_rd_stay:   cover property (disable iff (!ARESETn) rd_state == R_DATA && !(r_fire && RLAST));
  c_fsm_both_busy: cover property (disable iff (!ARESETn) wr_state != W_IDLE && rd_state != R_IDLE);
endmodule
bind axi4_fpv_top axi4_fsm_checker u_fsm (.*);
