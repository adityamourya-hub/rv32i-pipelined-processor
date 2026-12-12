# illegal_in_shadow.S -- an illegal instruction (and an ECALL) on the WRONG
# path of a taken branch / jump must be squashed, not trap.
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  TEST_CASE( 2, x6, 1, li x6, 1; beq x0, x0, 1f; .word 0x00000000; .word 0x02628333; 1: )
  TEST_CASE( 3, x6, 2, li x6, 2; j 1f; ecall; ebreak; 1: )
  TEST_CASE( 4, x6, 3, li x6, 3; la x5, 1f; jalr x0, 0(x5); lw x7, 2(x0); 1: )   # misaligned load in shadow
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
RVTEST_DATA_END
