## =============================================================================
## arty_a7_35t.xdc -- arty_rv32i_top on Digilent Arty A7-35T (xc7a35ticsg324-1L)
## Pins transcribed from Digilent "Arty-A7-35-Master.xdc" -- verify for your
## board revision. STATUS: written for Vivado; NOT executed here (no Vivado).
## =============================================================================
set_property -dict { PACKAGE_PIN E3  IOSTANDARD LVCMOS33 } [get_ports { CLK100MHZ }]
create_clock -name sys_clk_pin -period 10.000 -waveform {0 5} [get_ports { CLK100MHZ }]
## MMCM CLKOUT0 (50 MHz core clock) is derived automatically from sys_clk_pin.

set_property -dict { PACKAGE_PIN C2  IOSTANDARD LVCMOS33 } [get_ports { ck_rst }]
set_property -dict { PACKAGE_PIN H5  IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN J5  IOSTANDARD LVCMOS33 } [get_ports { led[1] }]
set_property -dict { PACKAGE_PIN T9  IOSTANDARD LVCMOS33 } [get_ports { led[2] }]
set_property -dict { PACKAGE_PIN T10 IOSTANDARD LVCMOS33 } [get_ports { led[3] }]
set_property -dict { PACKAGE_PIN G6  IOSTANDARD LVCMOS33 } [get_ports { led0_r }]
set_property -dict { PACKAGE_PIN F6  IOSTANDARD LVCMOS33 } [get_ports { led0_g }]
set_property -dict { PACKAGE_PIN G4  IOSTANDARD LVCMOS33 } [get_ports { led1_b }]
## USB-UART bridge: FPGA output towards the host is "uart_rxd_out" (D10)
set_property -dict { PACKAGE_PIN D10 IOSTANDARD LVCMOS33 } [get_ports { uart_rxd_out }]

## Asynchronous / human-speed I/O
set_false_path -from [get_ports { ck_rst }]
set_false_path -to   [get_ports { led[*] led0_r led0_g led1_b }]
## UART TX is registered inside the design; 115200 baud gives > 8 us per bit.
set_output_delay -clock [get_clocks -of_objects [get_pins u_mmcm/CLKOUT0]] 0.000 [get_ports uart_rxd_out]
set_false_path -to [get_ports uart_rxd_out]

set_property CFGBVS VCCO        [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CONFIG_MODE SPIx4               [current_design]
