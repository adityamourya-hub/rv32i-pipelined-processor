# x0_semantics.S -- x0 is hard-wired to zero: writes are discarded by every
# instruction format and x0 is never forwarded from the pipeline.
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  la x10, tdat
  TEST_CASE( 2, x6, 0,  addi x0, x0, 5; add x6, x0, x0 )          # d1: no EX/MEM forward of x0
  TEST_CASE( 3, x6, 0,  addi x0, x0, 5; nop; add x6, x0, x0 )     # d2: no MEM/WB forward
  TEST_CASE( 4, x6, 0,  addi x0, x0, 5; nop; nop; add x6, x0, x0 ) # d3: no regfile bypass
  TEST_CASE( 5, x6, 0,  lui x0, 0xfffff; or x6, x0, x0 )
  TEST_CASE( 6, x6, 0,  lw x0, 0(x10); add x6, x0, x0 )           # load to x0 (no stall needed)
  TEST_CASE( 7, x6, 0,  jal x0, 1f; 1: add x6, x0, x0 )           # jal x0 discards link
  TEST_CASE( 8, x6, 0,  auipc x0, 1; sub x6, x0, x0 )
  TEST_CASE( 9, x6, 0x77, li x5, 0x77; sw x5, 4(x10); sw x0, 8(x10); lw x6, 4(x10) )
  TEST_CASE(10, x6, 0,  lw x6, 8(x10) )                           # x0 stored as zero
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
tdat: .word 0xdeadbeef, 0, 0x12345678, 0
RVTEST_DATA_END
