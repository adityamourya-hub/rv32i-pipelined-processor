// -----------------------------------------------------------------------------
// rv32i_units.sv -- Datapath units of the RV32I pipeline (synthesizable)
//   rv32i_immgen   immediate generation (I/S/B/U/J)
//   rv32i_alu      32-bit ALU
//   rv32i_branch   branch condition unit
//   rv32i_regfile  32 x 32 register file, x0 hard-wired to 0, write-through
//   rv32i_store_align / rv32i_load_align   sub-word memory alignment
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none

module rv32i_immgen (
    input  logic [31:0] instr,
    input  logic [2:0]  imm_type,
    output logic [31:0] imm
);
    `include "rv32i_defs.svh"
    always_comb begin
        case (imm_type)
            IMM_S:   imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            IMM_B:   imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            IMM_U:   imm = {instr[31:12], 12'b0};
            IMM_J:   imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default: imm = {{20{instr[31]}}, instr[31:20]};                 // IMM_I
        endcase
    end
endmodule

module rv32i_alu (
    input  logic [3:0]  op,
    input  logic [31:0] a,
    input  logic [31:0] b,
    output logic [31:0] y
);
    `include "rv32i_defs.svh"
    always_comb begin
        case (op)
            ALU_SUB:  y = a - b;
            ALU_SLL:  y = a << b[4:0];
            ALU_SLT:  y = {31'd0, $signed(a) < $signed(b)};
            ALU_SLTU: y = {31'd0, a < b};
            ALU_XOR:  y = a ^ b;
            ALU_SRL:  y = a >> b[4:0];
            ALU_SRA:  y = $unsigned($signed(a) >>> b[4:0]);
            ALU_OR:   y = a | b;
            ALU_AND:  y = a & b;
            default:  y = a + b;                                             // ALU_ADD
        endcase
    end
endmodule

module rv32i_branch (
    input  logic [2:0]  funct3,
    input  logic [31:0] a,
    input  logic [31:0] b,
    output logic        take
);
    always_comb begin
        case (funct3)
            3'b000:  take = (a == b);                       // BEQ
            3'b001:  take = (a != b);                       // BNE
            3'b100:  take = ($signed(a) <  $signed(b));     // BLT
            3'b101:  take = ($signed(a) >= $signed(b));     // BGE
            3'b110:  take = (a <  b);                       // BLTU
            3'b111:  take = (a >= b);                       // BGEU
            default: take = 1'b0;                           // illegal, filtered by decoder
        endcase
    end
endmodule

// Two asynchronous read ports, one synchronous write port. A write and a read
// of the same register in the same cycle returns the NEW value (write-through),
// which resolves the WB -> ID (distance-3) RAW hazard without a stall.
module rv32i_regfile (
    input  logic        clk,
    input  logic        we,
    input  logic [4:0]  waddr,
    input  logic [31:0] wdata,
    input  logic [4:0]  raddr1,
    output logic [31:0] rdata1,
    input  logic [4:0]  raddr2,
    output logic [31:0] rdata2
);
    logic [31:0] regs [1:31];
    always_ff @(posedge clk)
        if (we && waddr != 5'd0) regs[waddr] <= wdata;
    always_comb begin
        rdata1 = (raddr1 == 5'd0) ? 32'd0 :
                 (we && waddr == raddr1) ? wdata : regs[raddr1];
        rdata2 = (raddr2 == 5'd0) ? 32'd0 :
                 (we && waddr == raddr2) ? wdata : regs[raddr2];
    end
endmodule

module rv32i_store_align (
    input  logic [2:0]  funct3,          // 000 SB, 001 SH, 010 SW
    input  logic [1:0]  addr_lo,
    input  logic [31:0] data,
    output logic [3:0]  wstrb,
    output logic [31:0] wdata
);
    always_comb begin
        case (funct3[1:0])
            2'b00:   begin wstrb = 4'b0001 << addr_lo;           wdata = {4{data[7:0]}};  end
            2'b01:   begin wstrb = addr_lo[1] ? 4'b1100 : 4'b0011; wdata = {2{data[15:0]}}; end
            default: begin wstrb = 4'b1111;                      wdata = data;            end
        endcase
    end
endmodule

module rv32i_load_align (
    input  logic [2:0]  funct3,          // 000 LB, 001 LH, 010 LW, 100 LBU, 101 LHU
    input  logic [1:0]  addr_lo,
    input  logic [31:0] rdata,
    output logic [31:0] value
);
    logic [7:0]  b;
    logic [15:0] h;
    always_comb begin
        b = rdata[8*addr_lo +: 8];
        h = addr_lo[1] ? rdata[31:16] : rdata[15:0];
        case (funct3)
            3'b000:  value = {{24{b[7]}}, b};
            3'b001:  value = {{16{h[15]}}, h};
            3'b100:  value = {24'd0, b};
            3'b101:  value = {16'd0, h};
            default: value = rdata;
        endcase
    end
endmodule

`default_nettype wire
