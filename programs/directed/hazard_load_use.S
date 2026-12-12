# hazard_load_use.S -- every consumer class directly after a load (1-cycle
# interlock, then MEM/WB forwarding of the load data): ALU rs1/rs2, store data,
# store address, branch operands, JALR base, load address (pointer chasing).
#include "riscv_test.h"
#include "test_macros.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  la x10, tdat
  li x9, 1
  li x11, 0x55
  TEST_CASE( 2, x6, 0x11,  lw x5, 0(x10); addi x6, x5, 1 )                  # ALU rs1
  TEST_CASE( 3, x6, 0x11,  lw x5, 0(x10); li x8, 1; add x6, x8, x5 )        # d2 rs2 (no stall)
  TEST_CASE( 4, x6, 0x0f,  lw x5, 0(x10); sub x6, x5, x9 )                  # ALU rs2 port (x9=1 below)
  TEST_CASE( 5, x6, 0x10,  lw x5, 0(x10); sw x5, 16(x10); lw x6, 16(x10) )  # store DATA + st->ld same word
  TEST_CASE( 6, x6, 0x55,  lw x5, 4(x10); sw x11, 0(x5); lw x6, 0(x5) )     # store ADDRESS (x11=0x55)
  TEST_CASE( 7, x6, 0x0c,  lw x5, 8(x10); lw x6, 0(x5) )                    # pointer chasing
  TEST_CASE( 8, x6, 1,     li x6, 0; lw x5, 0(x10); li x8, 0x10; bne x5, x8, 1f; li x6, 1; 1: )  # branch rs1
  TEST_CASE( 9, x6, 1,     li x6, 0; lw x5, 0(x10); beq x9, x5, 1f; li x6, 1; 1: )             # branch rs2
  TEST_CASE(10, x6, 0x42,  la x5, jtgt_ptr; lw x5, 0(x5); jalr x1, 0(x5); li x6, 0; j 2f; jalr_target_10: li x6, 0x42; 2: )  # JALR base
  TEST_CASE(11, x6, -1,    lb x5, 12(x10); add x6, x5, x0 )                 # LB sign-ext then use
  TEST_CASE(12, x6, 0xff,  lbu x5, 12(x10); add x6, x0, x5 )
  TEST_CASE(13, x6, 0x20,  lw x5, 0(x10); lw x8, 0(x10); add x6, x5, x8 )   # load, load, use both
  TEST_CASE(14, x6, 0,     li x6, 0; lw x5, 0(x10); bne x5, x9, 1f; li x6, 1; 1: )             # taken branch on load
  TEST_PASSFAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
  TEST_DATA
tdat:   .word 0x10, scratch, chase, 0x000000ff, 0
scratch: .word 0, 0, 0, 0
chase:  .word 0x0c
jtgt_ptr: .word jalr_target_10
RVTEST_DATA_END
