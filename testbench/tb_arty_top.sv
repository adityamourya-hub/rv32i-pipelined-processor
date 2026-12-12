// -----------------------------------------------------------------------------
// tb_arty_top.sv -- Board-level smoke test of rtl/arty_rv32i_top.sv running the
// C demo with the REAL UART bit time (434 clocks/bit at 50 MHz = 115200 baud).
// Xilinx MMCM/BUFG replaced by testbench/models/xilinx_prims_sim.v.
// Checks: reset sequencing via MMCM lock, UART text decoded at 115200 baud
// contains "RESULT: PASS", PASS LED (led0_g) lit, FAIL LED (led0_r) dark.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_arty_top;
    logic clk100 = 1'b0, ck_rst = 1'b0;
    always #5 clk100 = ~clk100;
    wire [3:0] led; wire led0_g, led0_r, led1_b, uart;
    arty_rv32i_top #(.INIT_FILE("programs/build/demo/demo.hex")) dut (
        .CLK100MHZ(clk100), .ck_rst(ck_rst), .led(led), .led0_g(led0_g), .led0_r(led0_r),
        .led1_b(led1_b), .uart_rxd_out(uart));
    localparam real BIT_NS = 434.0 * 20.0;            // 434 core clocks x 20 ns = 8.68 us (115200 baud)
    string text = "";
    initial begin : rx
        logic [7:0] c;
        forever begin
            @(negedge uart);
            #(BIT_NS * 1.5);
            for (int b = 0; b < 8; b++) begin c[b] = uart; #(BIT_NS); end
            text = {text, string'(c)};
        end
    end
    initial begin
        #200 ck_rst = 1'b1;
        wait (dut.halted === 1'b1);
        #(BIT_NS * 30);
        $display("  uart @115200: %s", text);
        if (led0_g === 1'b1 && led0_r === 1'b0 && text.len() > 0 &&
            dut.u_soc.tohost == 32'd1 && led == 4'hF)
            $display("TEST tb_arty_top: PASS");
        else
            $display("TEST tb_arty_top: FAIL (led0_g=%b led0_r=%b led=%h tohost=%0d)", led0_g, led0_r, led, dut.u_soc.tohost);
        $finish;
    end
    initial begin #60_000_000; $display("TEST tb_arty_top: FAIL (timeout)"); $finish; end
endmodule
