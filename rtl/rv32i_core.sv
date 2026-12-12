// -----------------------------------------------------------------------------
// rv32i_core.sv -- Classic 5-stage in-order RV32I pipeline (synthesizable)
//
//   IF -> ID -> EX -> MEM -> WB
//
// Memory interfaces are SYNCHRONOUS-READ (block-RAM style):
//   imem: the core drives imem_addr = next PC; the memory registers
//         mem[imem_addr] on every clock edge, so during a cycle the pair
//         (pc_f, imem_rdata) is the instruction being fetched.
//   dmem: address/strobes presented in MEM; read data returns in WB.
// Hazards: forwarding EX/MEM->EX and MEM/WB->EX, regfile write-through
//   (WB->ID), 1-cycle load-use stall, 2-cycle taken-branch/jump flush.
// Exceptions (illegal, ECALL, EBREAK, misaligned fetch/load/store) are
//   detected in EX and HALT the core precisely (no CSRs / trap vectors:
//   Zicsr and the privileged architecture are not implemented).
// Retirement trace: RVFI-style signals from WB (verification & perf counters).
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none
module rv32i_core #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst_n,
    // instruction memory
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    // data memory
    output logic [31:0] dmem_addr,
    output logic        dmem_re,
    output logic        dmem_we,
    output logic [3:0]  dmem_wstrb,
    output logic [31:0] dmem_wdata,
    input  logic [31:0] dmem_rdata,
    // status
    output logic        halted,
    output logic [2:0]  trap_cause,
    output logic [31:0] trap_pc,
    output logic [31:0] trap_instr,
    // retirement trace (one entry per instruction leaving WB)
    output logic        rvfi_valid,
    output logic [31:0] rvfi_pc,
    output logic [31:0] rvfi_pc_next,
    output logic [31:0] rvfi_insn,
    output logic        rvfi_trap,
    output logic [4:0]  rvfi_rd,
    output logic [31:0] rvfi_rd_wdata,
    output logic [31:0] rvfi_mem_addr,
    output logic [3:0]  rvfi_mem_rmask,
    output logic [3:0]  rvfi_mem_wmask,
    output logic [31:0] rvfi_mem_wdata,
    // performance / coverage events
    output logic        ev_load_use,
    output logic        ev_redirect,
    output logic [1:0]  ev_fwd_a,
    output logic [1:0]  ev_fwd_b,
    output logic        ev_ex_valid
);
    `include "rv32i_defs.svh"

    // =================================================================== IF
    logic [31:0] pc_f;
    logic        f_valid;                 // imem_rdata holds a fetched instruction
    logic        stall_f, stall_d, flush_d, bubble_e, load_use;
    logic        redirect;
    logic [31:0] redirect_pc;
    logic [31:0] pc_next;

    always_comb begin
        if (!f_valid)        pc_next = pc_f;            // reset warm-up: first fetch
        else if (redirect)   pc_next = redirect_pc;
        else if (stall_f)    pc_next = pc_f;
        else                 pc_next = pc_f + 32'd4;
    end
    assign imem_addr = pc_next;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc_f    <= RESET_PC;
            f_valid <= 1'b0;
        end else begin
            pc_f    <= pc_next;
            f_valid <= 1'b1;
        end
    end

    // ================================================================ IF/ID
    logic        d_valid;
    logic [31:0] d_pc, d_instr;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            d_valid <= 1'b0; d_pc <= 32'd0; d_instr <= 32'h0000_0013;
        end else if (flush_d) begin
            d_valid <= 1'b0;
        end else if (!stall_d) begin
            d_valid <= f_valid;                 // squash is owned by the hazard unit (flush_d)
            d_pc    <= pc_f;
            d_instr <= imem_rdata;
        end
    end

    // =================================================================== ID
    logic [4:0]  d_rs1, d_rs2, d_rd;
    logic        d_uses_rs1, d_uses_rs2, d_reg_write, d_alu_src_b, d_is_branch, d_is_jal;
    logic        d_is_jalr, d_mem_read, d_mem_write, d_is_ecall, d_is_ebreak, d_illegal;
    logic [3:0]  d_alu_op;
    logic [1:0]  d_alu_src_a, d_wb_sel;
    logic [2:0]  d_imm_type, d_funct3;
    logic [31:0] d_imm, d_rs1_data, d_rs2_data;

    rv32i_decoder u_dec (
        .instr(d_instr), .rs1(d_rs1), .rs2(d_rs2), .rd(d_rd),
        .uses_rs1(d_uses_rs1), .uses_rs2(d_uses_rs2), .reg_write(d_reg_write),
        .alu_op(d_alu_op), .alu_src_a(d_alu_src_a), .alu_src_b(d_alu_src_b),
        .imm_type(d_imm_type), .wb_sel(d_wb_sel), .is_branch(d_is_branch),
        .is_jal(d_is_jal), .is_jalr(d_is_jalr), .mem_read(d_mem_read),
        .mem_write(d_mem_write), .funct3(d_funct3), .is_ecall(d_is_ecall),
        .is_ebreak(d_is_ebreak), .illegal(d_illegal));

    rv32i_immgen u_imm (.instr(d_instr), .imm_type(d_imm_type), .imm(d_imm));

    logic        w_rf_we;
    logic [4:0]  w_rd;
    logic [31:0] w_wdata;
    rv32i_regfile u_rf (
        .clk(clk), .we(w_rf_we), .waddr(w_rd), .wdata(w_wdata),
        .raddr1(d_rs1), .rdata1(d_rs1_data), .raddr2(d_rs2), .rdata2(d_rs2_data));

    // ================================================================ ID/EX
    logic        e_valid, e_uses_rs1, e_uses_rs2, e_reg_write, e_alu_src_b, e_is_branch;
    logic        e_is_jal, e_is_jalr, e_mem_read, e_mem_write, e_is_ecall, e_is_ebreak, e_illegal;
    logic [31:0] e_pc, e_instr, e_imm, e_rs1_data, e_rs2_data;
    logic [4:0]  e_rs1, e_rs2, e_rd;
    logic [3:0]  e_alu_op;
    logic [1:0]  e_alu_src_a, e_wb_sel;
    logic [2:0]  e_funct3;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            e_valid <= 1'b0;
            e_pc <= 0; e_instr <= 32'h0000_0013; e_imm <= 0; e_rs1_data <= 0; e_rs2_data <= 0;
            e_rs1 <= 0; e_rs2 <= 0; e_rd <= 0; e_alu_op <= 0; e_alu_src_a <= 0; e_wb_sel <= 0;
            e_funct3 <= 0; e_uses_rs1 <= 0; e_uses_rs2 <= 0; e_reg_write <= 0; e_alu_src_b <= 0;
            e_is_branch <= 0; e_is_jal <= 0; e_is_jalr <= 0; e_mem_read <= 0; e_mem_write <= 0;
            e_is_ecall <= 0; e_is_ebreak <= 0; e_illegal <= 0;
        end else begin
            e_valid <= d_valid && !bubble_e;
            e_pc <= d_pc; e_instr <= d_instr; e_imm <= d_imm;
            e_rs1_data <= d_rs1_data; e_rs2_data <= d_rs2_data;
            e_rs1 <= d_rs1; e_rs2 <= d_rs2; e_rd <= d_rd;
            e_alu_op <= d_alu_op; e_alu_src_a <= d_alu_src_a; e_alu_src_b <= d_alu_src_b;
            e_wb_sel <= d_wb_sel; e_funct3 <= d_funct3;
            e_uses_rs1 <= d_uses_rs1; e_uses_rs2 <= d_uses_rs2;
            e_reg_write <= d_reg_write; e_is_branch <= d_is_branch; e_is_jal <= d_is_jal;
            e_is_jalr <= d_is_jalr; e_mem_read <= d_mem_read; e_mem_write <= d_mem_write;
            e_is_ecall <= d_is_ecall; e_is_ebreak <= d_is_ebreak; e_illegal <= d_illegal;
        end
    end

    // =================================================================== EX
    logic        m_valid, m_reg_write;
    logic [4:0]  m_rd;
    logic [31:0] m_result;
    logic        w_valid, w_reg_write;
    logic [1:0]  fwd_a, fwd_b;

    rv32i_forward_unit u_fwd (
        .e_rs1(e_rs1), .e_rs2(e_rs2),
        .m_valid(m_valid), .m_reg_write(m_reg_write), .m_rd(m_rd),
        .w_valid(w_valid), .w_reg_write(w_reg_write), .w_rd(w_rd),
        .fwd_a(fwd_a), .fwd_b(fwd_b));

    logic [31:0] rs1_v, rs2_v, alu_a, alu_b, alu_y, pc4_e, br_target, jalr_target, ex_result;
    logic        br_take;
    always_comb begin
        case (fwd_a)
            FWD_MEM: rs1_v = m_result;
            FWD_WB:  rs1_v = w_wdata;
            default: rs1_v = e_rs1_data;
        endcase
        case (fwd_b)
            FWD_MEM: rs2_v = m_result;
            FWD_WB:  rs2_v = w_wdata;
            default: rs2_v = e_rs2_data;
        endcase
        case (e_alu_src_a)
            ASRC_PC:   alu_a = e_pc;
            ASRC_ZERO: alu_a = 32'd0;
            default:   alu_a = rs1_v;
        endcase
        alu_b = (e_alu_src_b == BSRC_RS2) ? rs2_v : e_imm;
    end

    rv32i_alu    u_alu (.op(e_alu_op), .a(alu_a), .b(alu_b), .y(alu_y));
    rv32i_branch u_br  (.funct3(e_funct3), .a(rs1_v), .b(rs2_v), .take(br_take));

    assign pc4_e       = e_pc + 32'd4;
    assign br_target   = e_pc + e_imm;
    assign jalr_target = (rs1_v + e_imm) & ~32'd1;
    assign ex_result   = (e_wb_sel == WB_PC4) ? pc4_e : alu_y;

    wire        ctl_take   = (e_is_branch && br_take) || e_is_jal || e_is_jalr;
    wire [31:0] tgt        = e_is_jalr ? jalr_target : br_target;
    wire [31:0] e_pc_next  = ctl_take ? tgt : pc4_e;

    // ----- exceptions (precise: detected in EX for the oldest live instruction)
    logic       halt_pending;
    logic [2:0] e_cause;
    always_comb begin
        e_cause = TRAP_NONE;
        if (e_illegal)                                  e_cause = TRAP_ILLEGAL;
        else if (e_is_ecall)                            e_cause = TRAP_ECALL;
        else if (e_is_ebreak)                           e_cause = TRAP_EBREAK;
        else if (ctl_take && tgt[1])                    e_cause = TRAP_MISALIGN_FETCH;
        else if (e_mem_read &&
                 ((e_funct3[1:0] == 2'b01 && alu_y[0]) ||
                  (e_funct3[1:0] == 2'b10 && alu_y[1:0] != 2'b00)))
                                                        e_cause = TRAP_MISALIGN_LOAD;
        else if (e_mem_write &&
                 ((e_funct3[1:0] == 2'b01 && alu_y[0]) ||
                  (e_funct3[1:0] == 2'b10 && alu_y[1:0] != 2'b00)))
                                                        e_cause = TRAP_MISALIGN_STORE;
    end
    wire trap_ex = e_valid && (e_cause != TRAP_NONE) && !halt_pending;

    assign redirect    = e_valid && ctl_take && !trap_ex && !halt_pending;
    assign redirect_pc = tgt;

    rv32i_hazard_unit u_haz (
        .d_valid(d_valid), .d_rs1(d_rs1), .d_rs2(d_rs2),
        .d_uses_rs1(d_uses_rs1), .d_uses_rs2(d_uses_rs2),
        .e_valid(e_valid), .e_mem_read(e_mem_read), .e_rd(e_rd),
        .redirect(redirect), .trap_ex(trap_ex), .halt_pending(halt_pending),
        .stall_f(stall_f), .stall_d(stall_d), .flush_d(flush_d), .bubble_e(bubble_e),
        .load_use(load_use));

    // =============================================================== EX/MEM
    logic        m_mem_read, m_mem_write, m_trap;
    logic [2:0]  m_funct3, m_cause;
    logic [31:0] m_pc, m_instr, m_store_data, m_pc_next;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_valid <= 1'b0; m_reg_write <= 1'b0; m_rd <= 0; m_result <= 0;
            m_mem_read <= 1'b0; m_mem_write <= 1'b0; m_trap <= 1'b0; m_funct3 <= 0; m_cause <= 0;
            m_pc <= 0; m_instr <= 0; m_store_data <= 0; m_pc_next <= 0;
        end else begin
            m_valid     <= e_valid && !halt_pending;
            m_trap      <= trap_ex;
            m_cause     <= e_cause;
            m_reg_write <= e_reg_write && !trap_ex;
            m_mem_read  <= e_mem_read  && !trap_ex;
            m_mem_write <= e_mem_write && !trap_ex;
            m_rd <= e_rd; m_result <= ex_result; m_funct3 <= e_funct3;
            m_pc <= e_pc; m_instr <= e_instr; m_store_data <= rs2_v; m_pc_next <= e_pc_next;
        end
    end

    // ================================================================== MEM
    logic [3:0]  st_strb;
    logic [31:0] st_data;
    rv32i_store_align u_sta (.funct3(m_funct3), .addr_lo(m_result[1:0]), .data(m_store_data),
                             .wstrb(st_strb), .wdata(st_data));
    assign dmem_addr  = m_result;
    assign dmem_re    = m_valid && m_mem_read;
    assign dmem_we    = m_valid && m_mem_write;
    assign dmem_wstrb = dmem_we ? st_strb : 4'b0000;
    assign dmem_wdata = st_data;

    // =============================================================== MEM/WB
    logic        w_mem_read, w_trap;
    logic [2:0]  w_funct3, w_cause;
    logic [31:0] w_pc, w_instr, w_result, w_pc_next, w_mem_addr, w_mem_wdata;
    logic [3:0]  w_mem_wmask;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_valid <= 1'b0; w_reg_write <= 1'b0; w_rd <= 0; w_result <= 0; w_mem_read <= 1'b0;
            w_trap <= 1'b0; w_funct3 <= 0; w_cause <= 0; w_pc <= 0; w_instr <= 0; w_pc_next <= 0;
            w_mem_addr <= 0; w_mem_wdata <= 0; w_mem_wmask <= 0;
        end else begin
            w_valid <= m_valid; w_reg_write <= m_reg_write; w_rd <= m_rd; w_result <= m_result;
            w_mem_read <= m_mem_read; w_trap <= m_trap; w_funct3 <= m_funct3; w_cause <= m_cause;
            w_pc <= m_pc; w_instr <= m_instr; w_pc_next <= m_pc_next;
            w_mem_addr  <= m_result;
            w_mem_wmask <= dmem_wstrb;
            w_mem_wdata <= st_data & {{8{dmem_wstrb[3]}}, {8{dmem_wstrb[2]}}, {8{dmem_wstrb[1]}}, {8{dmem_wstrb[0]}}};
        end
    end

    // =================================================================== WB
    logic [31:0] ld_value;
    rv32i_load_align u_lda (.funct3(w_funct3), .addr_lo(w_result[1:0]), .rdata(dmem_rdata), .value(ld_value));
    assign w_wdata = w_mem_read ? ld_value : w_result;
    assign w_rf_we = w_valid && w_reg_write && (w_rd != 5'd0);

    // halt / trap status
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            halted <= 1'b0; trap_cause <= TRAP_NONE; trap_pc <= 0; trap_instr <= 0;
        end else if (w_valid && w_trap && !halted) begin
            halted <= 1'b1; trap_cause <= w_cause; trap_pc <= w_pc; trap_instr <= w_instr;
        end
    end
    assign halt_pending = halted || (m_valid && m_trap) || (w_valid && w_trap);

    // ============================================================ trace / perf
    assign rvfi_valid     = w_valid;
    assign rvfi_pc        = w_pc;
    assign rvfi_pc_next   = w_pc_next;
    assign rvfi_insn      = w_instr;
    assign rvfi_trap      = w_trap;
    assign rvfi_rd        = w_rf_we ? w_rd : 5'd0;
    assign rvfi_rd_wdata  = w_rf_we ? w_wdata : 32'd0;
    assign rvfi_mem_addr  = (w_mem_read || w_mem_wmask != 4'd0) ? w_mem_addr : 32'd0;
    assign rvfi_mem_rmask = w_mem_read ? 4'b1111 : 4'b0000;
    assign rvfi_mem_wmask = w_mem_wmask;
    assign rvfi_mem_wdata = w_mem_wdata;

    assign ev_load_use = load_use && !redirect && !halt_pending;
    assign ev_redirect = redirect;
    assign ev_fwd_a    = (e_valid && e_uses_rs1) ? fwd_a : FWD_REG;
    assign ev_fwd_b    = (e_valid && e_uses_rs2) ? fwd_b : FWD_REG;
    assign ev_ex_valid = e_valid;
endmodule
`default_nettype wire
