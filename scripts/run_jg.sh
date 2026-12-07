#!/usr/bin/env bash
# usage: run_jg.sh NAME TCL STATUS...   Runs JasperGold, keeps the log, then requires every
# named status file to end in PASS. No tool, no success.
set -uo pipefail
cd "$(dirname "$0")/.."
name="$1"; tcl="$2"; shift 2
JG="${JG:-jg}"; JG_FLAGS="${JG_FLAGS:--fpv -batch}"
command -v "$JG" >/dev/null 2>&1 || { echo "ERROR: JasperGold '$JG' not found. Nothing was proven. Set JG=/path/to/jg." >&2; exit 2; }
mkdir -p build/logs build/results build/jg
stamp="$(date +%Y%m%d_%H%M%S)_$$"; log="build/logs/${name}_${stamp}.log"
for s in "$@"; do [ -f "build/results/$s.status" ] && mv -f "build/results/$s.status" "build/results/$s.status.prev"; done
JG_BATCH=1 "$JG" $JG_FLAGS -proj "build/jg/${name}_${stamp}" -tcl "$tcl" </dev/null 2>&1 | tee "$log"
rc=${PIPESTATUS[0]}; fail=0
[ "$rc" -eq 0 ] || { echo "ERROR: JasperGold exited with $rc" >&2; fail=1; }
for s in "$@"; do
  f="build/results/$s.status"
  if [ ! -f "$f" ]; then echo "NOT RUN : $s" >&2; fail=1
  elif [ "$(tail -n 1 "$f")" != "PASS" ]; then echo "MISMATCH: $s (see $f)" >&2; fail=1
  else echo "as expected: $s"; fi
done
echo "log: $log"; exit $fail
