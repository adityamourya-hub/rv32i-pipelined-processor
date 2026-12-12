// -----------------------------------------------------------------------------
// rv32i_soc.sv -- RV32I core + memories + MMIO (synthesizable)
//
// Modified-Harvard memory system: IMEM (fetch) and DMEM (load/store) are
// separate block RAMs, both initialized from the SAME linked program image at
// address 0, so code and data share one address space as the linker expects.
// Consequence: stores do not modify IMEM (no self-modifying code; FENCE.I /
// Zifencei is not supported -- documented limitation).
//
// Address map (DMEM side)
//   0x0000_0000 .. DMEM_WORDS*4-1 : data RAM (wraps)
//   0x8000_0000  LED      W  [3:0] -> led
//   0x8000_0004  UART     W  [7:0] transmit byte      R [0] busy
//   0x8000_0008  TOHOST   W  test result (1 = pass, (n<<1)|1 = fail #n)
//   0x8000_000C  CYCLE    R  free-running cycle counter (no Zicsr -> MMIO)
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none
module rv32i_soc #(
    parameter int    IMEM_WORDS   = 4096,
    parameter int    DMEM_WORDS   = 4096,
    parameter        INIT_FILE    = "",
    parameter int    CLKS_PER_BIT = 434
) (
    input  logic        clk,
    input  logic        rst_n,
    output logic [3:0]  led,
    output logic        uart_tx,
    output logic        halted,
    output logic [2:0]  trap_cause,
    output logic [31:0] tohost,
    output logic        tohost_written
);
    logic [31:0] imem_addr, imem_rdata, dmem_addr, dmem_wdata, dmem_rdata, ram_rdata;
    logic        dmem_re, dmem_we;
    logic [3:0]  dmem_wstrb;

    /* verilator lint_off PINCONNECTEMPTY */
    rv32i_core u_core (
        .clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_re(dmem_re), .dmem_we(dmem_we),
        .dmem_wstrb(dmem_wstrb), .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .halted(halted), .trap_cause(trap_cause), .trap_pc(), .trap_instr(),
        .rvfi_valid(), .rvfi_pc(), .rvfi_pc_next(), .rvfi_insn(), .rvfi_trap(), .rvfi_rd(),
        .rvfi_rd_wdata(), .rvfi_mem_addr(), .rvfi_mem_rmask(), .rvfi_mem_wmask(), .rvfi_mem_wdata(),
        .ev_load_use(), .ev_redirect(), .ev_fwd_a(), .ev_fwd_b(), .ev_ex_valid());
    /* verilator lint_on PINCONNECTEMPTY */

    rv32i_imem #(.WORDS(IMEM_WORDS), .INIT_FILE(INIT_FILE)) u_imem (
        .clk(clk), .addr(imem_addr), .rdata(imem_rdata));

    wire is_mmio = dmem_addr[31];
    rv32i_dmem #(.WORDS(DMEM_WORDS), .INIT_FILE(INIT_FILE)) u_dmem (
        .clk(clk), .addr(dmem_addr), .re(dmem_re && !is_mmio),
        .wstrb(is_mmio ? 4'b0000 : dmem_wstrb), .wdata(dmem_wdata), .rdata(ram_rdata));

    // ------------------------------------------------------------------ MMIO
    logic        uart_busy, uart_start;
    logic [31:0] cycle, mmio_rdata;
    logic        sel_mmio_q;
    wire         mmio_we = dmem_we && is_mmio;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            led <= 4'd0; tohost <= 32'd0; tohost_written <= 1'b0; cycle <= 32'd0;
            uart_start <= 1'b0; mmio_rdata <= 32'd0; sel_mmio_q <= 1'b0;
        end else begin
            cycle      <= cycle + 1'b1;
            uart_start <= 1'b0;
            if (mmio_we) begin
                case (dmem_addr[4:2])
                    3'd0: led <= dmem_wdata[3:0];
                    3'd1: uart_start <= 1'b1;
                    3'd2: begin tohost <= dmem_wdata; tohost_written <= 1'b1; end
                    default: ;
                endcase
            end
            sel_mmio_q <= is_mmio;
            if (dmem_re && is_mmio) begin
                case (dmem_addr[4:2])
                    3'd0:    mmio_rdata <= {28'd0, led};
                    3'd1:    mmio_rdata <= {31'd0, uart_busy | uart_start};
                    3'd2:    mmio_rdata <= tohost;
                    3'd3:    mmio_rdata <= cycle;
                    default: mmio_rdata <= 32'd0;
                endcase
            end
        end
    end
    assign dmem_rdata = sel_mmio_q ? mmio_rdata : ram_rdata;

    logic [7:0] uart_byte;
    always_ff @(posedge clk) if (mmio_we && dmem_addr[4:2] == 3'd1) uart_byte <= dmem_wdata[7:0];
    uart_tx_lite #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_uart (
        .clk(clk), .rst_n(rst_n), .start(uart_start), .data(uart_byte), .busy(uart_busy), .tx(uart_tx));
endmodule
`default_nettype wire
