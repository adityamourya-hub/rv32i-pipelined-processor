// -----------------------------------------------------------------------------
// riscv_test.h -- Bare-metal test environment for the rv32i_pipeline core.
//
// Drop-in replacement for riscv-tests' env/p/riscv_test.h. The core implements
// only the RV32I base ISA (no Zicsr, no trap vectors), so this environment:
//   * zeroes x1..x31 (register file is not reset in hardware),
//   * performs no CSR / privilege setup,
//   * reports the result with ECALL: gp(x3) = 1 -> PASS,
//     gp = (n << 1) | 1 -> FAIL in test case n  (same convention as riscv-tests).
// The testbench checks halt cause == ECALL and gp after the core halts.
// -----------------------------------------------------------------------------
#ifndef _ENV_RV32I_PIPELINE_H
#define _ENV_RV32I_PIPELINE_H

#define RVTEST_RV32U  .macro init; .endm
#define RVTEST_RV64U  RVTEST_RV32U
#define TESTNUM gp

#define INIT_XREG                                                        \
  li x1, 0;  li x2, 0;  li x3, 0;  li x4, 0;  li x5, 0;  li x6, 0;       \
  li x7, 0;  li x8, 0;  li x9, 0;  li x10, 0; li x11, 0; li x12, 0;      \
  li x13, 0; li x14, 0; li x15, 0; li x16, 0; li x17, 0; li x18, 0;      \
  li x19, 0; li x20, 0; li x21, 0; li x22, 0; li x23, 0; li x24, 0;      \
  li x25, 0; li x26, 0; li x27, 0; li x28, 0; li x29, 0; li x30, 0;      \
  li x31, 0;

#define RVTEST_CODE_BEGIN                                                \
        .section .text.init;                                             \
        .align  6;                                                       \
        .globl _start;                                                   \
_start:                                                                  \
        INIT_XREG;                                                       \
        init;

#define RVTEST_CODE_END   unimp

#define RVTEST_PASS                                                      \
        fence;                                                           \
        li TESTNUM, 1;                                                   \
        li a7, 93;                                                       \
        li a0, 0;                                                        \
        ecall

#define RVTEST_FAIL                                                      \
        fence;                                                           \
1:      beqz TESTNUM, 1b;                                                \
        sll TESTNUM, TESTNUM, 1;                                         \
        or TESTNUM, TESTNUM, 1;                                          \
        li a7, 93;                                                       \
        addi a0, TESTNUM, 0;                                             \
        ecall

#define EXTRA_DATA
#define RVTEST_DATA_BEGIN                                                \
        EXTRA_DATA                                                       \
        .data;                                                           \
        .align 4; .global begin_signature; begin_signature:
#define RVTEST_DATA_END   .align 4; .global end_signature; end_signature:

#endif
