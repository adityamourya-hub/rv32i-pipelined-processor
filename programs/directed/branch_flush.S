# branch_flush.S -- wrong-path instructions after taken branches / jumps must
# never commit. Every shadow slot writes the "poison" register x31 or stores to
# a canary word; both must remain untouched.
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  la x10, canary
  li x31, 0
  TEST_CASE( 2, x31, 0,  beq x0, x0, 1f; li x31, 1; li x31, 2; 1: )                 # 2 shadow slots
  TEST_CASE( 3, x31, 0,  jal x0, 1f; li x31, 3; sw x10, 0(x10); 1: )                # store in shadow
  TEST_CASE( 4, x31, 0,  la x5, 1f; jalr x0, 0(x5); li x31, 4; li x31, 5; 1: )      # JALR shadow
  TEST_CASE( 5, x31, 0,  li x5, 1; bne x5, x0, 1f; addi x31, x31, 1; 1: beq x0, x0, 2f; addi x31, x31, 1; 2: ) # back-to-back taken
  TEST_CASE( 6, x6, 3,   li x6, 0; li x5, 3; 1: addi x6, x6, 1; blt x6, x5, 1b )    # backward loop
  TEST_CASE( 7, x6, 1,   li x6, 1; beq x0, x9, 1f; li x6, 2; 1: )                   # x9 = 0 -> taken
  TEST_CASE( 8, x6, 2,   li x6, 1; li x5, 1; beq x0, x5, 1f; li x6, 2; 1: )         # not taken: falls through
  TEST_CASE( 9, x1, 0,   jal x1, 1f; 1: la x5, 1b; sub x1, x1, x5 )                 # JAL link = pc+4
  TEST_CASE(10, x6, 0,   la x5, 1f; jalr x5, 0(x5); 1: la x6, 1b; sub x6, x5, x6 )  # JALR rd == rs1 (link written after use)
  TEST_CASE(11, x31, 0,  li x5, -1; bltu x0, x5, 1f; li x31, 6; 1: bge x5, x0, 2f; j 3f; 2: li x31, 7; 3: ) # signed/unsigned
  TEST_CASE(12, x6, 0,   lw x6, 0(x10) )                                            # canary unchanged
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
canary: .word 0, 0
RVTEST_DATA_END
