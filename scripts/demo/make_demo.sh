#!/usr/bin/env bash
# Regenerates docs/demo/*.png from a real run.
# Needs: iverilog, verilator, yosys, riscv64-unknown-elf-gcc, python3 + matplotlib + pillow.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p docs/demo
bash scripts/fetch_deps.sh
( time bash scripts/run_regression.sh ) > /tmp/regression_run.txt 2>&1 || true
python3 scripts/demo/term2png.py /tmp/regression_run.txt docs/demo/regression_run.png \
  --cmd '$ bash scripts/fetch_deps.sh && bash scripts/run_regression.sh' --title 'rv32i-pipelined-processor: full regression' --width 150
rm -rf programs/build/demo
{ echo '$ make -C programs demo'; make -C programs demo 2>&1 | grep -v -E 'Entering|Leaving'; echo
  echo '$ scripts/run_test.sh demo demo +MODE=demo +MAX_CYCLES=3000000'; scripts/run_test.sh demo demo +MODE=demo +MAX_CYCLES=3000000; echo
  echo '$ cat sim/demo/demo.uart'; cat sim/demo/demo.uart; echo; } > /tmp/c_demo.txt 2>&1
python3 scripts/demo/term2png.py /tmp/c_demo.txt docs/demo/c_program_on_core.png \
  --title 'C program compiled with riscv64-unknown-elf-gcc, running on the simulated RV32I SoC' --width 120
B=programs/build/directed/hazard_load_use
vvp -n sim/tb_rv32i.vvp +HEX=$B.hex +vcd > /dev/null
python3 scripts/demo/vcd2png.py tb_rv32i.vcd docs/demo/pipeline_waveform.png \
  --signals tb_rv32i.clk u_core.pc_f u_core.d_pc u_core.e_pc u_core.m_pc u_core.w_pc u_core.stall_f u_core.stall_d \
            u_core.flush_d u_core.fwd_a u_core.fwd_b u_core.rvfi_rd u_core.rvfi_rd_wdata --t0 200 --t1 560 \
  --title 'tb_rv32i.vcd, directed test hazard_load_use: PCs moving through IF/ID/EX/MEM/WB, load-use stalls and forwarding selects'
rm -f tb_rv32i.vcd
