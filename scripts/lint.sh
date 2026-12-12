#!/usr/bin/env bash
# Verilator -Wall lint of all synthesizable RTL (waivers: scripts/verilator_lint.vlt).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p results
VLT=scripts/verilator_lint.vlt
CORE="rtl/rv32i_decoder.sv rtl/rv32i_units.sv rtl/rv32i_hazard.sv rtl/rv32i_core.sv"
SOC="$CORE rtl/rv32i_mem.sv rtl/rv32i_soc.sv"
rc=0
lint() { local top=$1; shift
  if verilator --lint-only -Wall -Irtl $VLT --top-module "$top" "$@" > results/lint_$top.log 2>&1; then
     echo "LINT PASS  $top"; else echo "LINT FAIL  $top (see results/lint_$top.log)"; rc=1; fi; }
lint rv32i_core     $CORE
lint rv32i_soc      $SOC
# Board top: Xilinx primitives replaced by functional stand-ins for lint only.
lint arty_rv32i_top $SOC rtl/arty_rv32i_top.sv testbench/models/xilinx_prims_sim.v
exit $rc
