// -----------------------------------------------------------------------------
// rv32i_mem.sv -- Block-RAM style memories for the RV32I SoC (synthesizable)
//
// rv32i_imem : synchronous-read ROM/RAM, registers mem[addr] every clock edge.
// rv32i_dmem : synchronous-read RAM with per-byte write strobes.
// Both are initialized from a $readmemh image (INIT_FILE) -- supported by
// Vivado synthesis (BRAM INIT) and by all simulators used here. Addresses are
// byte addresses; the word index wraps modulo the memory size.
// Inference templates follow Xilinx UG901 (single-port, byte-write-enable).
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none

module rv32i_imem #(
    parameter int    WORDS     = 4096,             // 16 KiB
    parameter        INIT_FILE = ""
) (
    input  logic        clk,
    input  logic [31:0] addr,
    output logic [31:0] rdata
);
    localparam int AW = $clog2(WORDS);
    (* ram_style = "block" *) logic [31:0] mem [0:WORDS-1];
    initial begin
        for (int i = 0; i < WORDS; i++) mem[i] = 32'h0000_0013;   // NOP fill
        if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
    end
    always_ff @(posedge clk) rdata <= mem[addr[AW+1:2]];
endmodule

module rv32i_dmem #(
    parameter int    WORDS     = 4096,
    parameter        INIT_FILE = ""
) (
    input  logic        clk,
    input  logic [31:0] addr,
    input  logic        re,
    input  logic [3:0]  wstrb,
    input  logic [31:0] wdata,
    output logic [31:0] rdata
);
    localparam int AW = $clog2(WORDS);
    (* ram_style = "block" *) logic [31:0] mem [0:WORDS-1];
    initial begin
        for (int i = 0; i < WORDS; i++) mem[i] = 32'h0;
        if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
    end
    wire [AW-1:0] idx = addr[AW+1:2];
    always_ff @(posedge clk) begin
        for (int b = 0; b < 4; b++)
            if (wstrb[b]) mem[idx][8*b +: 8] <= wdata[8*b +: 8];
        if (re) rdata <= mem[idx];
    end
endmodule

// Minimal 8-N-1 transmitter for SoC debug output.
module uart_tx_lite #(
    parameter int CLKS_PER_BIT = 434                    // 50 MHz / 115200
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       start,
    input  logic [7:0] data,
    output logic       busy,
    output logic       tx
);
    localparam int CW = $clog2(CLKS_PER_BIT);
    logic [9:0]    shreg;
    logic [3:0]    nbits;
    logic [CW-1:0] cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shreg <= 10'h3FF; nbits <= 0; cnt <= 0; busy <= 1'b0;
        end else if (!busy) begin
            if (start) begin
                shreg <= {1'b1, data, 1'b0};          // stop, data[7:0], start (LSB first)
                nbits <= 4'd10; cnt <= 0; busy <= 1'b1;
            end
        end else if (cnt == CW'(CLKS_PER_BIT-1)) begin
            cnt   <= 0;
            shreg <= {1'b1, shreg[9:1]};
            nbits <= nbits - 1'b1;
            if (nbits == 4'd1) busy <= 1'b0;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end
    assign tx = busy ? shreg[0] : 1'b1;
endmodule

`default_nettype wire
