# AXI4 (INCR) JasperGold FPV repo

One slave (`rtl/axi4_slave.sv`), one forward-progress counter, spurious-counterexample demos
and data integrity on the write AND read interface, one injected bug, coverage/vacuity checks.

## Scope (honest limits)
INCR bursts only, 4-byte beats, aligned, no 4KB crossing, single outstanding burst per direction,
IDs echoed on BID/RID. No FIXED/WRAP, narrow transfers, exclusives, QoS/REGION/CACHE/LOCK.
Proofs use `AxLEN <= FPV_MAX_LEN` (default 7): an UNDER-approximation of AXI4's 256 beats.

## Layout
| path | content |
|---|---|
| `rtl/axi4_slave.sv` | reference slave; parameter `BUG` (0 = good, 1 = injected bug) |
| `fpv/env_protocol.sv` | master assumptions + protocol assertions (IDs, RLAST, retention, single outstanding) |
| `fpv/forward_progress.sv` | `fp_counter` (the ONE counter) + bounded and liveness properties |
| `fpv/data_integrity.sv` | write interface (BID, BRESP), read interface (RID, RRESP, zero data on error), symbolic data |
| `fpv/spurious.sv` | spurious CEX demo, write interface (AW/W join) and read interface (RLAST) |
| `fpv/fsm.sv` | write FSM (3 states) and read FSM (2 states): state obligations + state/transition covers; see `docs/fsm.md` |
| `fpv/coverage.sv` | cover points + vacuity demo |
| `tcl/` | JasperGold scripts, `scripts/` runners, `sim/` random simulation |

![Lint](output/lint_and_sanity_check.png)

## Commands
    make lint            SIM=auto|xrun|verilator      syntax check only
    make sim-sanity      SIM=auto|xrun|verilator      random simulation, NOT formal
    make formal          protocol + progress + integrity (3 JasperGold runs)
    make spurious        write and read abstraction demos (9 runs)
    make bug             BUG=1 injected, expected to fail
    make coverage        cover points, vacuity demo, check_cov
    make complexity      before/after table: runtime, flops, verdicts (build/results/complexity.md)

![Design info](output/get_design_info.png)

## The counter and forward progress
`fp_counter` keeps free-running accepted/done counters (mod 16) per direction plus a wait counter.
* bounded: response VALID within `FP_MAX_LAT` cycles (safety, works with reset free)
* conservation: accepted - done <= 1, no premature / duplicate response
* acceptance: an idle slave never withholds AWREADY / ARREADY
* liveness (`FPV_LIVENESS`): `s_eventually` completion, only under MASTER fairness (BREADY, RREADY, WVALID)
  and `!mid_reset`; removing BREADY fairness must produce a CEX (`fp_no_fairness`)

## Spurious counterexamples
Write: abstraction remembers only HOW MANY halves (AW, W) arrived -> `a_bvalid_needs_both` fails.
Replay on the concrete model (`sp2`) does not reach the bad state -> spurious. Refine (remember WHICH)
-> proven (`sp5`). `sp4` checks the abstraction is an over-approximation. `sp6` injects a genuine bug:
its CEX replays. Read: forgetting the beat counter frees RLAST -> `a_rlast_exact` fails (`sr1`);
adding counter + length proves it (`sr3`); the real slave proves `a_rlast_correct` in `formal_all`.

## Data integrity
Write interface: BID echoes AWID; BRESP is SLVERR iff ANY beat addressed a word >= NUM_REGS.
Read interface: RID echoes ARID; RRESP per beat; RDATA zero on error; for a symbolic word address
`sym_addr` an independent reference model predicts RDATA from master-side writes (any burst beat,
any WSTRB), so write-data integrity is proven through the read path.



## Injected bug (BUG=1)
Write burst address does not increment. Expected failing assertions:
`a_sym_rdata` and `a_di_bresp`. `make sim-sanity` shows the same bug firing in random simulation.

![Counterexample](output/counter_example.png)

## Complexity reduction (before / after)
`make complexity` proves the SAME set (every protocol and forward-progress assertion) on four designs
and writes `build/results/complexity.md`: flops, prove seconds, proven/cex counts, and whether the
verdicts equal the baseline. `c2_big` (64 registers, nothing abstracted) is BEFORE; `c3_big_cut`
(storage cut with `stopat`) is AFTER and is a sound reduction only while `same_as_base` = yes.
`c4_len3` shrinks AxLEN to 3: an UNDER-approximation, shown for contrast, not a sound reduction.
The numbers come from your JasperGold run; none are included here. Flop count and `stopat` syntax are
version dependent and print `n/a` / a warning if the tool rejects them.

## Coverage and vacuity
`c_*` points must all be covered. `COV_NAIVE` + `VACUITY_DEMO`: a naive property is "proven" only
because an over-constraint forbids AW; its cover `c_aw_hs` is unreachable. Without the assumption the
property fails. `check_cov` (version/licence dependent) measures stimuli/COI/proof coverage.

![Coverage](output/coverage.png)
