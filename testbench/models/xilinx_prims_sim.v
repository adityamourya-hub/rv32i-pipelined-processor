// -----------------------------------------------------------------------------
// xilinx_prims_sim.v -- SIMULATION-ONLY functional stand-ins for the Xilinx
// primitives used by rtl/arty_rv32i_top.sv (MMCME2_BASE, BUFG), so the board
// top can be simulated / linted without the Vivado UNISIM library.
// Only the configuration used here is modelled: CLKOUT0 = CLKIN1 / 2.
// Never add this file to a synthesis file list.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNUSEDPARAM */
/* verilator lint_off UNDRIVEN */
module BUFG (input wire I, output wire O);
    assign O = I;
endmodule
module MMCME2_BASE #(
    parameter real    CLKIN1_PERIOD = 10.0, parameter integer DIVCLK_DIVIDE = 1,
    parameter real    CLKFBOUT_MULT_F = 10.0, parameter real CLKOUT0_DIVIDE_F = 20.0,
    parameter         STARTUP_WAIT = "FALSE"
) (
    input  wire CLKIN1, input wire CLKFBIN, output wire CLKFBOUT, output wire CLKFBOUTB,
    output reg  CLKOUT0 = 1'b0, output wire CLKOUT0B, output wire CLKOUT1, output wire CLKOUT1B,
    output wire CLKOUT2, output wire CLKOUT2B, output wire CLKOUT3, output wire CLKOUT3B,
    output wire CLKOUT4, output wire CLKOUT5, output wire CLKOUT6,
    output reg  LOCKED = 1'b0, input wire PWRDWN, input wire RST
);
    integer n = 0;
    always @(posedge CLKIN1) begin
        CLKOUT0 <= ~CLKOUT0;                       // 100 MHz / 2 = 50 MHz
        if (RST) begin n <= 0; LOCKED <= 1'b0; end
        else if (n < 20) n <= n + 1; else LOCKED <= 1'b1;
    end
    assign CLKFBOUT = CLKIN1;
endmodule
