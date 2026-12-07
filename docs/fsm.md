# AXI4 slave FSMs (INCR, single outstanding)

Two independent FSMs. `fpv/fsm.sv` tracks the states from handshakes only.

## Write FSM

```mermaid
flowchart TD
    START(( )) --> W_IDLE
    W_IDLE["<b>W_IDLE</b><br/>AWREADY=1 WREADY=0 BVALID=0"]
    W_DATA["<b>W_DATA</b><br/>AWREADY=0 WREADY=1 BVALID=0"]
    W_RESP["<b>W_RESP</b><br/>AWREADY=0 WREADY=0 BVALID=1"]

    W_IDLE -->|"AW handshake"| W_DATA
    W_DATA -->|"W beat, not WLAST"| W_DATA
    W_DATA -->|"W beat with WLAST"| W_RESP
    W_RESP -->|"BVALID and not BREADY"| W_RESP
    W_RESP -->|"B handshake"| W_IDLE
```

| transition | action in the RTL |
|---|---|
| W_IDLE to W_DATA | latch AWID and AWADDR, clear the error flag |
| W_DATA to W_DATA | write the beat, address += 4, accumulate the error flag |
| W_DATA to W_RESP | BVALID set to 1, BRESP = SLVERR if any beat hit word >= NUM_REGS, else OKAY |
| W_RESP to W_RESP | hold BID and BRESP stable |
| W_RESP to W_IDLE | BVALID cleared |

| state | RTL condition | AWREADY | WREADY | BVALID |
|---|---|---|---|---|
| W_IDLE | `!aw_pend && !BVALID` | 1 | 0 | 0 |
| W_DATA | `aw_pend && !BVALID` | 0 | 1 | 0 |
| W_RESP | `BVALID` | 0 | 0 | 1 |

## Read FSM

```mermaid
flowchart TD
    START(( )) --> R_IDLE
    R_IDLE["<b>R_IDLE</b><br/>ARREADY=1 RVALID=0"]
    R_DATA["<b>R_DATA</b><br/>ARREADY=0 RVALID=1"]

    R_IDLE -->|"AR handshake"| R_DATA
    R_DATA -->|"R beat, not RLAST"| R_DATA
    R_DATA -->|"RVALID and not RREADY"| R_DATA
    R_DATA -->|"R beat with RLAST"| R_IDLE
```

| transition | action in the RTL |
|---|---|
| R_IDLE to R_DATA | latch ARID and ARLEN, load beat 0 |
| R_DATA to R_DATA (beat accepted) | load the next beat, beat counter + 1, RLAST set on beat ARLEN |
| R_DATA to R_DATA (stalled) | hold RDATA, RRESP, RID and RLAST stable |
| R_DATA to R_IDLE | RVALID cleared |

| state | RTL condition | ARREADY | RVALID |
|---|---|---|---|
| R_IDLE | `!rd_busy` | 1 | 0 |
| R_DATA | `rd_busy` | 0 | 1 |

## How the FSMs map to checks

* `fpv/fsm.sv` asserts the output obligations of each state (`a_fsm_*`) and covers every state and
  transition (`c_fsm_*`). All covers must be reachable, otherwise a proof about that state is vacuous.
* Forward progress: leaving `W_RESP` or `R_DATA` is the liveness property (`a_live_b`, `a_live_r`),
  conditional on BREADY and RREADY fairness. A stuck FSM is exactly a failed liveness property.
* The injected bug `BUG=1` does not change the FSM. The write address stays stuck but the state
  sequence remains legal, so the FSM checks stay quiet and the data-integrity checks catch it.
  State-machine checks alone are not enough.
