# Program the Arty A7-35T over USB-JTAG (volatile). NOT executed here (no board).
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t*] 0]
current_hw_device $dev
set_property PROGRAM.FILE vivado/out/arty_rv32i_top.bit $dev
program_hw_devices $dev
puts "Programmed $dev -- open a terminal at 115200 8-N-1 on the Arty USB-UART"
close_hw_manager
