// -----------------------------------------------------------------------------
// rv32i_defs.svh -- Shared encodings for the RV32I pipeline (include inside a
// module body; localparams are module-scoped, so multiple inclusion is safe).
// -----------------------------------------------------------------------------
/* verilator lint_off UNUSEDPARAM */  // each includer uses a subset
// Major opcodes (RISC-V Unprivileged ISA, Table 70 "RV32I Base")
localparam logic [6:0] OP_LUI    = 7'b0110111;
localparam logic [6:0] OP_AUIPC  = 7'b0010111;
localparam logic [6:0] OP_JAL    = 7'b1101111;
localparam logic [6:0] OP_JALR   = 7'b1100111;
localparam logic [6:0] OP_BRANCH = 7'b1100011;
localparam logic [6:0] OP_LOAD   = 7'b0000011;
localparam logic [6:0] OP_STORE  = 7'b0100011;
localparam logic [6:0] OP_IMM    = 7'b0010011;
localparam logic [6:0] OP_REG    = 7'b0110011;
localparam logic [6:0] OP_FENCE  = 7'b0001111;
localparam logic [6:0] OP_SYSTEM = 7'b1110011;

// ALU operations
localparam logic [3:0] ALU_ADD  = 4'd0;
localparam logic [3:0] ALU_SUB  = 4'd1;
localparam logic [3:0] ALU_SLL  = 4'd2;
localparam logic [3:0] ALU_SLT  = 4'd3;
localparam logic [3:0] ALU_SLTU = 4'd4;
localparam logic [3:0] ALU_XOR  = 4'd5;
localparam logic [3:0] ALU_SRL  = 4'd6;
localparam logic [3:0] ALU_SRA  = 4'd7;
localparam logic [3:0] ALU_OR   = 4'd8;
localparam logic [3:0] ALU_AND  = 4'd9;

// Operand selects
localparam logic [1:0] ASRC_RS1  = 2'd0;
localparam logic [1:0] ASRC_PC   = 2'd1;
localparam logic [1:0] ASRC_ZERO = 2'd2;
localparam logic       BSRC_RS2  = 1'b0;
localparam logic       BSRC_IMM  = 1'b1;

// Write-back select
localparam logic [1:0] WB_ALU = 2'd0;
localparam logic [1:0] WB_MEM = 2'd1;
localparam logic [1:0] WB_PC4 = 2'd2;

// Immediate formats
localparam logic [2:0] IMM_I = 3'd0;
localparam logic [2:0] IMM_S = 3'd1;
localparam logic [2:0] IMM_B = 3'd2;
localparam logic [2:0] IMM_U = 3'd3;
localparam logic [2:0] IMM_J = 3'd4;

// Forwarding selects
localparam logic [1:0] FWD_REG = 2'd0;   // value read in ID (incl. WB->ID bypass)
localparam logic [1:0] FWD_MEM = 2'd1;   // EX/MEM result (1 instruction older)
localparam logic [1:0] FWD_WB  = 2'd2;   // MEM/WB result (2 instructions older)

// Trap causes (core halts; no privileged architecture / CSRs implemented)
localparam logic [2:0] TRAP_NONE           = 3'd0;
localparam logic [2:0] TRAP_ECALL          = 3'd1;
localparam logic [2:0] TRAP_EBREAK         = 3'd2;
localparam logic [2:0] TRAP_ILLEGAL        = 3'd3;
localparam logic [2:0] TRAP_MISALIGN_FETCH = 3'd4;
localparam logic [2:0] TRAP_MISALIGN_LOAD  = 3'd5;
localparam logic [2:0] TRAP_MISALIGN_STORE = 3'd6;
/* verilator lint_on UNUSEDPARAM */
