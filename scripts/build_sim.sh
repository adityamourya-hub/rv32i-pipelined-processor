#!/usr/bin/env bash
# Compile tb_rv32i with Icarus Verilog -> sim/tb_rv32i.vvp
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p sim
RTL="rtl/rv32i_decoder.sv rtl/rv32i_units.sv rtl/rv32i_hazard.sv rtl/rv32i_core.sv rtl/rv32i_mem.sv rtl/rv32i_soc.sv"
# Icarus prints a benign 'sorry: constant selects in always_* processes' note for
# always_comb sensitivity (it conservatively includes the whole vector).
iverilog -g2012 -Irtl -o sim/tb_rv32i.vvp testbench/tb_rv32i.sv $RTL 2>&1 | grep -v "constant selects" || true
test -f sim/tb_rv32i.vvp
