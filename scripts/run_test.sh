#!/usr/bin/env bash
# =============================================================================
# run_test.sh <suite> <name> [extra tb plusargs...]
# Runs one program on the RTL (tb_rv32i) AND on the Python ISS, then compares
# trace + final registers + data memory. Output in sim/<suite>/<name>.*
#   MODE defaults to riscvtest; trap tests use +MODE=trap +EXPECT_CAUSE=n and
#   the PC of the symbol 'trap_here' (looked up from the .sym file).
# Exit status 0 only if the TB verdict AND the ISS comparison both PASS.
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/.."
suite=$1; name=$2; shift 2
B=programs/build/$suite/$name
O=sim/$suite; mkdir -p $O
name=${OUTNAME:-$name}   # OUTNAME: run one program under another result name
[ -f sim/tb_rv32i.vvp ] || scripts/build_sim.sh >/dev/null
extra=("$@")
if printf '%s\n' "${extra[@]:-}" | grep -q "MODE=trap"; then
  pc=$(awk '$3=="trap_here"{print $1}' $B.sym)
  extra+=("+EXPECT_PC=$pc")
fi
vvp -n sim/tb_rv32i.vvp +HEX=$B.hex +TRACE=$O/$name.rtl.trace +REGS=$O/$name.rtl.regs \
    +DMEM=$O/$name.rtl.dmem +COV=$O/$name.cov +UART=$O/$name.uart "${extra[@]}" > $O/$name.tb.log 2>&1
tb_ok=0; grep -q "TEST tb_rv32i.*PASS" $O/$name.tb.log && tb_ok=1
if printf '%s\n' "${extra[@]:-}" | grep -q "MODE=demo"; then
  # demo program reads MMIO (UART busy, cycle counter) -> timing dependent,
  # so it is checked by output/TOHOST only, not by ISS lock-step comparison.
  cmp_ok=1; echo "TEST compare $suite/$name: SKIPPED (MMIO timing-dependent)" > $O/$name.cmp.log
else
  python3 verification/rv32i_iss.py $B.bin --trace $O/$name.iss.trace --regs $O/$name.iss.regs \
      --dmem $O/$name.iss.dmem > $O/$name.iss.log 2>&1
  python3 verification/compare_trace.py --name $suite/$name \
      --rtl $O/$name.rtl.trace --iss $O/$name.iss.trace \
      --rtl-regs $O/$name.rtl.regs --iss-regs $O/$name.iss.regs \
      --rtl-dmem $O/$name.rtl.dmem --iss-dmem $O/$name.iss.dmem > $O/$name.cmp.log 2>&1
  cmp_ok=0; grep -q "PASS" $O/$name.cmp.log && cmp_ok=1
fi
perf=$(grep -o "cycles=.*CPI=[0-9.]*" $O/$name.tb.log | head -1)
if [ $tb_ok = 1 ] && [ $cmp_ok = 1 ]; then
  printf "PASS  %-28s %s\n" "$suite/$name" "$perf"; exit 0
else
  printf "FAIL  %-28s tb=%s iss_cmp=%s  (%s)\n" "$suite/$name" $tb_ok $cmp_ok "$O/$name.*.log"
  grep -h "FAIL\|mismatch\|retire #" $O/$name.tb.log $O/$name.cmp.log | head -3 | sed 's/^/      /'
  exit 1
fi
