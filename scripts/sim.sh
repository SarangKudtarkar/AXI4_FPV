#!/usr/bin/env bash
# usage: scripts/sim.sh lint | sanity        SIM=auto|xrun|verilator  (default auto: xrun, else verilator)
# Verilator >= 5 or Xcelium. Syntax check / random simulation only. NOT a formal result.
set -euo pipefail
cd "$(dirname "$0")/.."
XRUN="${XRUN:-xrun}"; VERILATOR="${VERILATOR:-verilator}"
have_xrun() { command -v "$XRUN" >/dev/null 2>&1; }
have_verilator() {
  command -v "$VERILATOR" >/dev/null 2>&1 || return 1
  local v; v="$("$VERILATOR" --version | awk '{print $2}')"; [ "${v%%.*}" -ge 5 ] 2>/dev/null
}
case "${SIM:-auto}" in
  auto)      if have_xrun; then tool=xrun; elif have_verilator; then tool=verilator; else tool=none; fi ;;
  xrun)      if have_xrun; then tool=xrun; else tool=none; fi ;;
  verilator) if have_verilator; then tool=verilator; else tool=none; fi ;;
  *) echo "SIM must be auto, xrun or verilator" >&2; exit 1 ;;
esac
[ "$tool" != none ] || { echo "ERROR: no usable tool for SIM=${SIM:-auto} (xrun or verilator>=5); nothing was checked" >&2; exit 2; }
RTL="rtl/axi4_slave.sv"
FPV="fpv/env_protocol.sv fpv/forward_progress.sv fpv/data_integrity.sv fpv/fsm.sv fpv/coverage.sv fpv/top.sv"
SP="fpv/spurious.sv"
mkdir -p build/sim
echo "tool: $tool"

if [ "${1:-}" = lint ]; then
  rc=0
  lint_one() {   # TOP FILES...
    local top="$1"; shift
    if [ "$tool" = xrun ]; then
      "$XRUN" ${XRUN_FLAGS:-} -sv -elaborate -timescale 1ns/1ps -incdir fpv -xmlibdirname build/sim/lint.d -top "$top" "$@" >build/sim/lint_$top.log 2>&1
    else
      "$VERILATOR" --lint-only -Wno-fatal -Wno-lint -Wno-style -Ifpv --top-module "$top" "$@" >build/sim/lint_$top.log 2>&1 && ! grep -q '%Error' build/sim/lint_$top.log
    fi || { echo "LINT FAIL $top (see build/sim/lint_$top.log)"; rc=1; return 0; }
    echo "lint ok  $top"
  }
  lint_one axi4_fpv_top $RTL $FPV
  for t in sp_abstract_top sp_concrete_top sp_check_top sp_replay_top spr_abstract_top spr_check_top; do lint_one "$t" $SP; done
  [ $rc -eq 0 ] && echo "LINT OK (syntax only, no formal result)"
  exit $rc
fi

[ "${1:-}" = sanity ] || { echo "usage: $0 lint|sanity" >&2; exit 1; }
out="build/sim/${tool}_$(date +%Y%m%d_%H%M%S)_$$"; mkdir -p "$out"
if [ "$tool" = xrun ]; then FAIL_RE='ASRTST'; ERR_RE='\*E,'; else FAIL_RE='Assertion failed'; ERR_RE='%Error'; fi
one() {   # NAME DEFINE   (DEFINE may be empty)
  local name="$1" def="$2" d s; d="$out/$name"; mkdir -p "$d"
  local -a dargs=()
  if [ "$tool" = xrun ]; then
    [ -z "$def" ] || dargs=(-define "$def")
    "$XRUN" ${XRUN_FLAGS:-} -sv -elaborate -timescale 1ns/1ps -incdir fpv -xmlibdirname "$d/xcelium.d" -l "$d/build.log" \
      -top tb_random ${dargs[@]+"${dargs[@]}"} $RTL $FPV sim/tb_random.sv >/dev/null 2>&1 || { cat "$d/build.log"; echo "$name: elaboration failed"; return 1; }
  else
    [ -z "$def" ] || dargs=("+define+$def")
    "$VERILATOR" --binary --timing --assert -Wno-fatal -Ifpv --top-module tb_random -j 0 --Mdir "$d/obj" -o sim \
      ${dargs[@]+"${dargs[@]}"} $RTL $FPV sim/tb_random.sv >"$d/build.log" 2>&1 || { cat "$d/build.log"; echo "$name: build failed"; return 1; }
  fi
  for s in 0 1 2 3; do
    if [ "$tool" = xrun ]; then
      "$XRUN" ${XRUN_FLAGS:-} -R -xmlibdirname "$d/xcelium.d" -svseed "$((s+11))" "+SYM=$s" -l "$d/seed$s.log" >/dev/null 2>&1 || true
    else
      "$d/obj/sim" "+SYM=$s" "+verilator+seed+$((s+11))" "+verilator+error+limit+100000000" >"$d/seed$s.log" 2>&1 || true
    fi
    grep -q SIM_DONE "$d/seed$s.log" || { echo "$name: simulation did not finish, see $d/seed$s.log"; return 1; }
  done
  cat "$d"/seed[0-3].log > "$d/all.log"
}
fired() { grep -E "$FAIL_RE" "$1" | grep -oE "\ba[m]?_[a-z0-9_]+" | sort -u | tr '\n' ' ' || true; }
rc=0
one reference "" || exit 1
if grep -qE "$FAIL_RE|$ERR_RE" "$out/reference/all.log"; then
  echo "reference : UNEXPECTED: $(fired "$out/reference/all.log") (see $out/reference/all.log)"; rc=1
else echo "reference : quiet (no assertion or assumption violated)"; fi
one bug1 "FPV_BUG=1" || exit 1
f="$(fired "$out/bug1/all.log")"
if grep -qE "($FAIL_RE).*\b(a_sym_rdata|a_di_bresp)\b" "$out/bug1/all.log"; then echo "bug1 (stuck write address): detected by: $f"
else echo "bug1 (stuck write address): NOT detected; fired: $f (see $out/bug1/all.log)"; rc=1; fi
echo "logs: $out"
echo "random simulation sanity only ($tool); not a formal result"
exit $rc
