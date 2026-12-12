#!/usr/bin/env bash
# Open-source Xilinx 7-series synthesis (Yosys synth_xilinx) -> resource ESTIMATE.
# NOT Vivado: no place & route, no timing closure. Usage: scripts/yosys_synth_xc7.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=results/yosys; mkdir -p $OUT
CORE="rtl/rv32i_decoder.sv rtl/rv32i_units.sv rtl/rv32i_hazard.sv rtl/rv32i_core.sv"
SOC="$CORE rtl/rv32i_mem.sv rtl/rv32i_soc.sv"
HEX=programs/build/demo/demo.hex
[ -f $HEX ] || (cd programs && make demo >/dev/null)
run() { local top=$1 files=$2 extra=$3
  yosys -q -l $OUT/synth_xc7_$top.log -p "
    read_verilog -sv -Irtl $files;
    $extra
    synth_xilinx -family xc7 -top $top -flatten;
    tee -o $OUT/utilization_xc7_$top.txt stat" >/dev/null
  echo "== $top"
  grep -E "Number of cells|LUT[1-6] |FD[CPRS]E|RAMB|DSP48|CARRY4|RAM(32|64)|MUXF|BUFG|MMCM" $OUT/utilization_xc7_$top.txt | sed 's/^ */  /'
}
run rv32i_core "$CORE" ""
run rv32i_soc  "$SOC"  "chparam -set INIT_FILE \"$HEX\" rv32i_soc;"
run arty_rv32i_top "$SOC rtl/arty_rv32i_top.sv" "chparam -set INIT_FILE \"$HEX\" arty_rv32i_top;"
