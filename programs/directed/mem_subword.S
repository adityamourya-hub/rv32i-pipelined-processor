# mem_subword.S -- byte/half stores at every offset, sign/zero-extended loads at
# every offset, store->load to the same word back-to-back, mixed widths.
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  la x10, buf
  li x5, 0x11; sb x5, 0(x10)
  li x5, 0x82; sb x5, 1(x10)
  li x5, 0x33; sb x5, 2(x10)
  li x5, 0xf4; sb x5, 3(x10)
  TEST_CASE( 2, x6, 0xf4338211, lw x6, 0(x10) )
  TEST_CASE( 3, x6, 0xffffff82, lb x6, 1(x10) )
  TEST_CASE( 4, x6, 0x00000082, lbu x6, 1(x10) )
  TEST_CASE( 5, x6, 0xfffffff4, lb x6, 3(x10) )
  TEST_CASE( 6, x6, 0xffff8211, lh x6, 0(x10) )
  TEST_CASE( 7, x6, 0x0000f433, lhu x6, 2(x10) )
  TEST_CASE( 8, x6, 0xfffff433, lh x6, 2(x10) )
  TEST_CASE( 9, x6, 0xbeef8211, li x5, 0xbeef; sh x5, 2(x10); lw x6, 0(x10) )        # st->ld same word
  TEST_CASE(10, x6, 0xbeefaa11, li x5, 0xaa; sb x5, 1(x10); lw x6, 0(x10) )
  TEST_CASE(11, x6, 0x0000cafe, li x5, 0x1234cafe; sh x5, 4(x10); lhu x6, 4(x10) )
  TEST_CASE(12, x6, 0x1234cafe, li x5, 0x1234cafe; sw x5, 8(x10); lw x6, 8(x10) )
  TEST_CASE(13, x6, 0x12,       lbu x6, 11(x10) )
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
buf: .word 0, 0, 0, 0
RVTEST_DATA_END
