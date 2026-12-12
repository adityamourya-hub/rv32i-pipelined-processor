// -----------------------------------------------------------------------------
// rv32i_hazard.sv -- Hazard detection and forwarding control (synthesizable)
//
// rv32i_hazard_unit
//   * Load-use: the instruction in ID reads a register that the LOAD in EX
//     will write. Load data is only available in WB (synchronous DMEM), so ID
//     and IF stall for one cycle and a bubble enters EX; afterwards the value
//     is forwarded MEM/WB -> EX.
//   * Control: a taken branch / JAL / JALR resolved in EX redirects the PC and
//     flushes the two younger instructions (IF/ID, ID/EX) -- static
//     not-taken prediction, 2-cycle penalty.
//   * Trap: an exception in EX (illegal, ECALL, EBREAK, misaligned) freezes
//     fetch and flushes everything younger; older instructions in MEM/WB
//     complete normally (precise halt).
//   Priority: halt/trap > redirect (flush) > load-use stall.
//
// rv32i_forward_unit
//   EX/MEM -> EX has priority over MEM/WB -> EX: when BOTH older instructions
//   write the same rd, the younger (EX/MEM) value is the architecturally
//   correct one. x0 is never forwarded.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none

module rv32i_hazard_unit (
    input  logic       d_valid,
    input  logic [4:0] d_rs1,
    input  logic [4:0] d_rs2,
    input  logic       d_uses_rs1,
    input  logic       d_uses_rs2,
    input  logic       e_valid,
    input  logic       e_mem_read,
    input  logic [4:0] e_rd,
    input  logic       redirect,      // taken branch / jump in EX
    input  logic       trap_ex,       // exception detected in EX
    input  logic       halt_pending,  // trap already in MEM/WB or core halted
    output logic       stall_f,
    output logic       stall_d,
    output logic       flush_d,       // squash IF/ID
    output logic       bubble_e,      // squash ID/EX (bubble)
    output logic       load_use
);
    assign load_use = d_valid && e_valid && e_mem_read && (e_rd != 5'd0) &&
                      ((d_uses_rs1 && d_rs1 == e_rd) || (d_uses_rs2 && d_rs2 == e_rd));

    wire stop = trap_ex | halt_pending;
    assign stall_f  = stop | (load_use & ~redirect);
    assign stall_d  = load_use & ~redirect & ~stop;
    assign flush_d  = redirect | stop;
    assign bubble_e = redirect | stop | load_use;
endmodule

module rv32i_forward_unit (
    input  logic [4:0] e_rs1,
    input  logic [4:0] e_rs2,
    input  logic       m_valid,
    input  logic       m_reg_write,
    input  logic [4:0] m_rd,
    input  logic       w_valid,
    input  logic       w_reg_write,
    input  logic [4:0] w_rd,
    output logic [1:0] fwd_a,
    output logic [1:0] fwd_b
);
    `include "rv32i_defs.svh"
    wire m_hit1 = m_valid && m_reg_write && (m_rd != 5'd0) && (m_rd == e_rs1);
    wire w_hit1 = w_valid && w_reg_write && (w_rd != 5'd0) && (w_rd == e_rs1);
    wire m_hit2 = m_valid && m_reg_write && (m_rd != 5'd0) && (m_rd == e_rs2);
    wire w_hit2 = w_valid && w_reg_write && (w_rd != 5'd0) && (w_rd == e_rs2);
    assign fwd_a = m_hit1 ? FWD_MEM : w_hit1 ? FWD_WB : FWD_REG;
    assign fwd_b = m_hit2 ? FWD_MEM : w_hit2 ? FWD_WB : FWD_REG;
endmodule

`default_nettype wire
