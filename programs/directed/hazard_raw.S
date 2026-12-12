# hazard_raw.S -- RAW dependencies at distance 1..4 on rs1 and rs2, long chains.
# Distance 1 -> EX/MEM forward, 2 -> MEM/WB forward, 3 -> regfile write-through,
# 4 -> no hazard. Self-checking (riscv-tests TEST_CASE convention).
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  TEST_CASE( 2, x6, 11,  li x5, 10; addi x6, x5, 1 )                         # d1 rs1
  TEST_CASE( 3, x6, 11,  li x5, 10; nop; addi x6, x5, 1 )                    # d2 rs1
  TEST_CASE( 4, x6, 11,  li x5, 10; nop; nop; addi x6, x5, 1 )               # d3 rs1
  TEST_CASE( 5, x6, 11,  li x5, 10; nop; nop; nop; addi x6, x5, 1 )          # d4
  TEST_CASE( 6, x6, 7,   li x5, 10; li x8, 3; sub x6, x5, x8 )               # d1 rs2, d2 rs1
  TEST_CASE( 7, x6, -7,  li x5, 10; li x8, 3; sub x6, x8, x5 )               # d1 rs1, d2 rs2
  TEST_CASE( 8, x6, 20,  li x5, 10; add x6, x5, x5 )                         # same reg both ports
  TEST_CASE( 9, x6, 36,  li x5, 1; add x5, x5, x5; add x5, x5, x5; addi x5, x5, 5; slli x5, x5, 2; add x6, x5, x0 ) # chain
  TEST_CASE(10, x6, 0x12345678, lui x5, 0x12345; addi x6, x5, 0x678 )         # LUI -> ADDI
  TEST_CASE(11, x6, 1,   li x5, -1; li x8, 1; sltu x6, x8, x5 )
  TEST_CASE(12, x6, 0xff, li x5, 0xf0; li x8, 0x0f; or x6, x5, x8 )
  TEST_CASE(13, x6, 0x8,  auipc x5, 0; auipc x8, 0; sub x6, x8, x5; addi x6, x6, 4 )
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
RVTEST_DATA_END
