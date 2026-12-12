// -----------------------------------------------------------------------------
// arty_rv32i_top.sv -- Arty A7-35T top level for the RV32I SoC
//
//   CLK100MHZ -> MMCME2_BASE -> 50 MHz core clock (conservative start point;
//   raise CORE_MHZ only after Vivado timing reports positive slack).
//   led[3:0]  : program-controlled LED register (MMIO 0x8000_0000)
//   led0_g    : halted & tohost == 1 (PASS)     led0_r : halted, other result (FAIL / trap)
//   led1_b    : heartbeat (core clock alive)
//   uart_rxd_out (D10): 115200 8-N-1 debug output (MMIO 0x8000_0004)
//   ck_rst (C2, active low) : reset
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none
module arty_rv32i_top #(
    parameter        INIT_FILE = "programs/build/demo/demo.hex"
) (
    input  logic       CLK100MHZ,
    input  logic       ck_rst,
    output logic [3:0] led,
    output logic       led0_g,
    output logic       led0_r,
    output logic       led1_b,
    output logic       uart_rxd_out
);
    logic clk, locked, clkfb, clk_u;
    MMCME2_BASE #(
        .CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(10.0),
        .CLKOUT0_DIVIDE_F(20.0), .STARTUP_WAIT("FALSE")
    ) u_mmcm (
        .CLKIN1(CLK100MHZ), .CLKFBIN(clkfb), .CLKFBOUT(clkfb), .CLKFBOUTB(),
        .CLKOUT0(clk_u), .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(),
        .LOCKED(locked), .PWRDWN(1'b0), .RST(~ck_rst));
    BUFG u_bufg (.I(clk_u), .O(clk));

    // reset: asynchronous assert, synchronous release
    (* ASYNC_REG = "TRUE" *) logic [1:0] rst_sr;
    always_ff @(posedge clk or negedge ck_rst)
        if (!ck_rst) rst_sr <= 2'b00; else rst_sr <= {rst_sr[0], locked};
    wire rst_n = rst_sr[1];

    logic        halted, tohost_written;
    logic [2:0]  trap_cause;
    logic [31:0] tohost;
    rv32i_soc #(.INIT_FILE(INIT_FILE), .CLKS_PER_BIT(434)) u_soc (
        .clk(clk), .rst_n(rst_n), .led(led), .uart_tx(uart_rxd_out),
        .halted(halted), .trap_cause(trap_cause), .tohost(tohost), .tohost_written(tohost_written));

    logic [25:0] hb;
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) hb <= 0; else hb <= hb + 1'b1;
    assign led1_b = hb[25];
    assign led0_g = halted &&  (tohost_written && tohost == 32'd1);
    assign led0_r = halted && !(tohost_written && tohost == 32'd1) && (trap_cause != 3'd0);
endmodule
`default_nettype wire
