// -----------------------------------------------------------------------------
// rv32i_decoder.sv -- Combinational RV32I instruction decoder (synthesizable)
//
// Strict legality checking: every encoding outside RV32I (incl. M-extension
// funct7, CSR/Zicsr, FENCE.I/Zifencei, MRET/WFI, compressed) sets `illegal`.
// FENCE is architecturally a no-op on this single-hart, in-order core with no
// caches and is executed as one.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none
module rv32i_decoder (
    input  logic [31:0] instr,
    output logic [4:0]  rs1,
    output logic [4:0]  rs2,
    output logic [4:0]  rd,
    output logic        uses_rs1,
    output logic        uses_rs2,
    output logic        reg_write,
    output logic [3:0]  alu_op,
    output logic [1:0]  alu_src_a,
    output logic        alu_src_b,
    output logic [2:0]  imm_type,
    output logic [1:0]  wb_sel,
    output logic        is_branch,
    output logic        is_jal,
    output logic        is_jalr,
    output logic        mem_read,
    output logic        mem_write,
    output logic [2:0]  funct3,
    output logic        is_ecall,
    output logic        is_ebreak,
    output logic        illegal
);
    `include "rv32i_defs.svh"

    logic [6:0] opcode, funct7;
    assign opcode = instr[6:0];
    assign funct3 = instr[14:12];
    assign funct7 = instr[31:25];
    assign rs1    = instr[19:15];
    assign rs2    = instr[24:20];
    assign rd     = instr[11:7];

    // ALU op for OP / OP-IMM from funct3 (+ instr[30] for SUB / SRA)
    function automatic logic [3:0] alu_from_f3(input logic [2:0] f3, input logic alt, input logic is_reg);
        case (f3)
            3'b000:  alu_from_f3 = (is_reg && alt) ? ALU_SUB : ALU_ADD;
            3'b001:  alu_from_f3 = ALU_SLL;
            3'b010:  alu_from_f3 = ALU_SLT;
            3'b011:  alu_from_f3 = ALU_SLTU;
            3'b100:  alu_from_f3 = ALU_XOR;
            3'b101:  alu_from_f3 = alt ? ALU_SRA : ALU_SRL;
            3'b110:  alu_from_f3 = ALU_OR;
            default: alu_from_f3 = ALU_AND;
        endcase
    endfunction

    always_comb begin
        uses_rs1 = 1'b0;  uses_rs2 = 1'b0;  reg_write = 1'b0;
        alu_op = ALU_ADD; alu_src_a = ASRC_RS1; alu_src_b = BSRC_IMM;
        imm_type = IMM_I; wb_sel = WB_ALU;
        is_branch = 1'b0; is_jal = 1'b0; is_jalr = 1'b0;
        mem_read = 1'b0;  mem_write = 1'b0;
        is_ecall = 1'b0;  is_ebreak = 1'b0;
        illegal = 1'b0;

        if (instr[1:0] != 2'b11) begin
            illegal = 1'b1;                                   // compressed / all-zero
        end else begin
            case (opcode)
                OP_LUI: begin
                    reg_write = 1'b1; alu_src_a = ASRC_ZERO; imm_type = IMM_U;
                end
                OP_AUIPC: begin
                    reg_write = 1'b1; alu_src_a = ASRC_PC; imm_type = IMM_U;
                end
                OP_JAL: begin
                    reg_write = 1'b1; is_jal = 1'b1; imm_type = IMM_J; wb_sel = WB_PC4;
                end
                OP_JALR: begin
                    reg_write = 1'b1; is_jalr = 1'b1; uses_rs1 = 1'b1; wb_sel = WB_PC4;
                    illegal = (funct3 != 3'b000);
                end
                OP_BRANCH: begin
                    is_branch = 1'b1; uses_rs1 = 1'b1; uses_rs2 = 1'b1; imm_type = IMM_B;
                    illegal = (funct3 == 3'b010) || (funct3 == 3'b011);
                end
                OP_LOAD: begin
                    reg_write = 1'b1; mem_read = 1'b1; uses_rs1 = 1'b1; wb_sel = WB_MEM;
                    illegal = (funct3 == 3'b011) || (funct3 == 3'b110) || (funct3 == 3'b111);
                end
                OP_STORE: begin
                    mem_write = 1'b1; uses_rs1 = 1'b1; uses_rs2 = 1'b1; imm_type = IMM_S;
                    illegal = (funct3 > 3'b010);
                end
                OP_IMM: begin
                    reg_write = 1'b1; uses_rs1 = 1'b1;
                    alu_op = alu_from_f3(funct3, instr[30], 1'b0);
                    if (funct3 == 3'b001) illegal = (funct7 != 7'b0000000);
                    if (funct3 == 3'b101) illegal = (funct7 != 7'b0000000) && (funct7 != 7'b0100000);
                end
                OP_REG: begin
                    reg_write = 1'b1; uses_rs1 = 1'b1; uses_rs2 = 1'b1; alu_src_b = BSRC_RS2;
                    alu_op = alu_from_f3(funct3, instr[30], 1'b1);
                    illegal = !((funct7 == 7'b0000000) ||
                                (funct7 == 7'b0100000 && (funct3 == 3'b000 || funct3 == 3'b101)));
                end
                OP_FENCE: begin
                    illegal = (funct3 != 3'b000);                 // FENCE.I (Zifencei) unsupported
                end
                OP_SYSTEM: begin
                    is_ecall  = (instr == 32'h0000_0073);
                    is_ebreak = (instr == 32'h0010_0073);
                    illegal   = !(is_ecall || is_ebreak);         // no Zicsr / privileged instr.
                end
                default: illegal = 1'b1;
            endcase
        end
        if (illegal) begin                                        // no side effects
            reg_write = 1'b0; mem_read = 1'b0; mem_write = 1'b0;
            is_branch = 1'b0; is_jal = 1'b0; is_jalr = 1'b0;
        end
    end
endmodule
`default_nettype wire
