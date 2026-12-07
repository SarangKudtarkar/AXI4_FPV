JG       ?= jg
JG_FLAGS ?= -fpv -batch
export JG JG_FLAGS
RUN := scripts/run_jg.sh
.PHONY: help lint sim-sanity formal spurious bug coverage complexity all clean
help:
	@echo "targets: lint sim-sanity (SIM=auto|xrun|verilator)  formal spurious bug coverage all clean   JG=$(JG)"
lint:
	scripts/sim.sh lint
sim-sanity:
	scripts/sim.sh sanity
formal:
	$(RUN) formal tcl/run_formal.tcl formal_all fp_liveness fp_no_fairness
spurious:
	$(RUN) spurious tcl/run_spurious.tcl sp1_abstract sp2_replay sp3_concrete sp4_relation sp5_refined sp6_genuine sr1_abstract sr2_relation sr3_refined
bug:
	$(RUN) bug tcl/run_bug.tcl bug1_stuck_addr
coverage:
	$(RUN) coverage tcl/run_coverage.tcl cov_functional cov_vacuity cov_naive_real
complexity:
	$(RUN) complexity tcl/run_complexity.tcl complexity
	@cat build/results/complexity.md
all: lint formal spurious bug coverage complexity
clean:
	rm -rf build/jg build/results build/sim
