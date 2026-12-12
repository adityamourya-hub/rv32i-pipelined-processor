# forward_priority.S -- two (or three) older in-flight instructions write the
# SAME destination: the youngest value (EX/MEM) must win over MEM/WB, and the
# MEM/WB value must win over the stale register-file contents.
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  la x10, tdat
  TEST_CASE( 2, x6, 2,   addi x5, x0, 1; addi x5, x0, 2; add x6, x5, x0 )            # MEM beats WB (rs1)
  TEST_CASE( 3, x6, 2,   addi x5, x0, 1; addi x5, x0, 2; add x6, x0, x5 )            # MEM beats WB (rs2)
  TEST_CASE( 4, x6, 3,   addi x5, x0, 1; addi x5, x0, 2; addi x5, x0, 3; add x6, x5, x0 ) # triple write
  TEST_CASE( 5, x6, 7,   lw x5, 0(x10); addi x5, x0, 7; add x6, x5, x0 )             # ALU (MEM) beats load (WB)
  TEST_CASE( 6, x6, 0x99, addi x5, x0, 7; lw x5, 4(x10); nop; add x6, x5, x0 )       # load (WB) beats older ALU
  TEST_CASE( 7, x6, 4,   addi x5, x0, 1; addi x5, x5, 1; addi x5, x5, 1; addi x5, x5, 1; add x6, x5, x0 ) # accumulate
  TEST_CASE( 8, x6, 2,   addi x5, x0, 1; addi x5, x0, 2; sw x5, 8(x10); lw x6, 8(x10) ) # store data priority
  TEST_CASE( 9, x6, 1,   li x6, 0; addi x5, x0, 9; addi x5, x0, 3; li x8, 3; beq x5, x8, 1f; j 2f; 1: li x6, 1; 2: ) # branch operand priority
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
tdat: .word 0x55, 0x99, 0, 0
RVTEST_DATA_END
