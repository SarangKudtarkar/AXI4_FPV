# AXI4 slave FSMs (INCR, single outstanding)

Two independent FSMs. States are tracked by `fpv/fsm.sv` from handshakes only.

## Write FSM
```mermaid
stateDiagram-v2
  [*] --> W_IDLE
  W_IDLE --> W_DATA : AW handshake (latch AWID, AWADDR; clear error)
  W_DATA --> W_DATA : W beat, not WLAST (addr += 4, accumulate error)
  W_DATA --> W_RESP : W beat with WLAST (BVALID <= 1, BRESP = error ? SLVERR : OKAY)
  W_RESP --> W_RESP : BVALID && !BREADY (hold BID, BRESP)
  W_RESP --> W_IDLE : B handshake
```
| state | RTL condition | AWREADY | WREADY | BVALID |
|---|---|---|---|---|
| W_IDLE | `!aw_pend && !BVALID` | 1 | 0 | 0 |
| W_DATA | `aw_pend && !BVALID`  | 0 | 1 | 0 |
| W_RESP | `BVALID`              | 0 | 0 | 1 |

## Read FSM
```mermaid
stateDiagram-v2
  [*] --> R_IDLE
  R_IDLE --> R_DATA : AR handshake (latch ARID, ARLEN; load beat 0)
  R_DATA --> R_DATA : R beat, not RLAST (load next beat, rcnt++)
  R_DATA --> R_DATA : RVALID && !RREADY (hold RDATA, RRESP, RID, RLAST)
  R_DATA --> R_IDLE : R beat with RLAST
```
| state | RTL condition | ARREADY | RVALID |
|---|---|---|---|
| R_IDLE | `!rd_busy` | 1 | 0 |
| R_DATA | `rd_busy`  | 0 | 1 |

## How the FSMs map to checks
* `fpv/fsm.sv` asserts the output obligations of each state (`a_fsm_*`) and covers every state and
  transition (`c_fsm_*`): all must be reachable, otherwise a proof about that state is vacuous.
* Forward progress: leaving `W_RESP` / `R_DATA` is the liveness property (`a_live_b`, `a_live_r`),
  conditional on BREADY / RREADY fairness. A stuck FSM is exactly a failed liveness property.
* Injected bug `BUG=1` does not change the FSM (the address stays stuck, the state sequence is
  legal), so the FSM checks stay quiet and the data-integrity checks catch it. This shows why
  state-machine checks alone are not enough.
