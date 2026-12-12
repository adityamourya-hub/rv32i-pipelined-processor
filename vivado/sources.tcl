# Synthesizable RTL for arty_rv32i_top (testbench / simulation models excluded).
set rtl_sources [list \
    rtl/rv32i_decoder.sv rtl/rv32i_units.sv rtl/rv32i_hazard.sv rtl/rv32i_core.sv \
    rtl/rv32i_mem.sv rtl/rv32i_soc.sv rtl/arty_rv32i_top.sv ]
