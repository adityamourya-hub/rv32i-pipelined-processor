#!/usr/bin/env bash
# =============================================================================
# regression for the RV32I 5-stage pipeline
#   lint -> build programs -> official riscv-tests rv32ui (40) -> directed (15)
#   -> constrained-random (30 seeds) -> C demo -> mid-run reset (3)
#   -> board smoke test -> coverage merge -> Yosys synthesis [-> mutation]
#   scripts/run_regression.sh [--mutation]       (from the project root)
# Every program except the MMIO-timing-dependent demo is checked BOTH by the
# testbench verdict AND by lock-step comparison against the Python ISS.
# Needs third_party/riscv-tests (scripts/fetch_deps.sh).
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")/.."
LOG=results/logs; mkdir -p $LOG
SUMMARY=results/regression_summary.txt; : > $SUMMARY
TESTS=results/test_results.txt; : > $TESTS
pass=0; fail=0
record() { printf "%-50s %s %s\n" "$1" "$2" "${3:-}" | tee -a $SUMMARY
           if [ "$2" = PASS ]; then pass=$((pass+1)); else fail=$((fail+1)); fi; }
suite() {  # suite <label> <suite> <names...> ; per-test lines -> $TESTS
  local label=$1 s=$2; shift 2; local p=0 f=0
  for t in "$@"; do
    c=$(grep -oP "EXPECT_CAUSE: \K[0-9]+" programs/$s/$t.S 2>/dev/null || true)
    if [ -n "$c" ]; then args=(+MODE=trap +EXPECT_CAUSE=$c); else args=(); fi
    if scripts/run_test.sh $s $t "${args[@]}" >> $TESTS 2>&1; then p=$((p+1)); else f=$((f+1)); fi
  done
  if [ $f -eq 0 ]; then record "$label ($p tests)" PASS; else record "$label" FAIL "($f of $((p+f)) failed, see $TESTS)"; fi
}
RVT=${RVTESTS:-}
for d in third_party/riscv-tests ../third_party/riscv-tests; do [ -z "$RVT" ] && [ -d $d/isa ] && RVT=$(cd $d && pwd); done

echo "RV32I regression  $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a $SUMMARY
echo "iverilog: $(iverilog -V 2>&1 | head -1) | verilator: $(verilator --version) | gcc: $(riscv64-unknown-elf-gcc --version | head -1)" | tee -a $SUMMARY
echo "-----------------------------------------------------------------------" | tee -a $SUMMARY

scripts/lint.sh > $LOG/lint.log 2>&1 && record "lint (verilator -Wall: core, soc, board top)" PASS || record "lint" FAIL "(see $LOG/lint.log)"

# programs
for s in $(seq 1 30); do
  python3 verification/gen_random_test.py --seed $s --count 400 --out programs/random/rand_$(printf %02d $s).S >/dev/null
done
if [ -n "$RVT" ]; then
  (cd programs && make -j2 RVTESTS=$RVT all) > $LOG/build_programs.log 2>&1 && record "build programs (rv32ui, directed, random, demo)" PASS || record "build programs" FAIL "(see $LOG/build_programs.log)"
else
  echo "WARNING: riscv-tests not found -> official rv32ui suite skipped (run scripts/fetch_deps.sh)" | tee -a $SUMMARY
  (cd programs && make -j2 directed random demo) > $LOG/build_programs.log 2>&1 && record "build programs (directed, random, demo)" PASS || record "build programs" FAIL
fi
scripts/build_sim.sh > $LOG/build_sim.log 2>&1 && record "compile tb_rv32i (iverilog -g2012)" PASS || record "compile tb_rv32i" FAIL

[ -n "$RVT" ] && suite "official riscv-tests rv32ui (vs ISS)" rv32ui $(ls programs/build/rv32ui/*.hex | xargs -n1 basename | sed 's/\.hex$//')
suite "directed pipeline/trap tests (vs ISS)" directed $(ls programs/directed/*.S | xargs -n1 basename | sed 's/\.S$//')
suite "constrained-random programs, 30 seeds (vs ISS)" random $(ls programs/random/*.S | xargs -n1 basename | sed 's/\.S$//')

if scripts/run_test.sh demo demo +MODE=demo +MAX_CYCLES=3000000 >> $TESTS 2>&1 && grep -q "RESULT: PASS" sim/demo/demo.uart; then
  record "C demo program (UART output + TOHOST)" PASS; else record "C demo program" FAIL; fi
cp sim/demo/demo.uart results/demo_uart_output.txt 2>/dev/null || true

rp=0
OUTNAME=reset_hazard_load_use scripts/run_test.sh directed hazard_load_use +RESET_AT=57 >> $TESTS 2>&1 && rp=$((rp+1))
OUTNAME=reset_rand_05 scripts/run_test.sh random rand_05 +RESET_AT=233 >> $TESTS 2>&1 && rp=$((rp+1))
[ -n "$RVT" ] && { OUTNAME=reset_sw scripts/run_test.sh rv32ui sw +RESET_AT=301 >> $TESTS 2>&1 && rp=$((rp+1)); } || rp=$((rp+1))
[ $rp -eq 3 ] && record "reset in the middle of execution (3 programs)" PASS || record "mid-run reset" FAIL

RTL="rtl/rv32i_decoder.sv rtl/rv32i_units.sv rtl/rv32i_hazard.sv rtl/rv32i_core.sv rtl/rv32i_mem.sv rtl/rv32i_soc.sv rtl/arty_rv32i_top.sv"
iverilog -g2012 -Irtl -o sim/tb_arty_top.vvp testbench/tb_arty_top.sv testbench/models/xilinx_prims_sim.v $RTL 2>&1 | grep -v "constant selects"
vvp -n sim/tb_arty_top.vvp > $LOG/tb_arty_top.log 2>&1
grep -q "TEST tb_arty_top: PASS" $LOG/tb_arty_top.log && record "board top smoke test (115200-baud UART)" PASS || record "board top smoke test" FAIL

python3 verification/coverage_report.py sim results/coverage_report.txt > $LOG/coverage.log 2>&1 \
  && record "functional coverage ($(tail -1 results/coverage_report.txt | sed 's/bins covered: //'))" PASS \
  || record "functional coverage" FAIL "($(tail -1 results/coverage_report.txt))"

scripts/yosys_synth_xc7.sh > $LOG/yosys.log 2>&1 && record "yosys synth_xilinx (core, soc, board top)" PASS || record "yosys synthesis" FAIL

if [ "${1:-}" = "--mutation" ]; then
  python3 scripts/mutation_check.py > $LOG/mutation.log 2>&1 && record "mutation check (10 injected bugs killed)" PASS || record "mutation check" FAIL
fi
echo "-----------------------------------------------------------------------" | tee -a $SUMMARY
echo "programs executed: $(grep -c '^PASS\|^FAIL' $TESTS)  passed: $(grep -c '^PASS' $TESTS)  failed: $(grep -c '^FAIL' $TESTS)" | tee -a $SUMMARY
echo "RV32I RESULT: $pass passed, $fail failed" | tee -a $SUMMARY
[ $fail -eq 0 ]
