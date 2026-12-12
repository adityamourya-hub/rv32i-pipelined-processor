# trap_misaligned_load.S -- LW from a non-word-aligned address
# EXPECT_CAUSE: 5
# Precise-halt check: the older store/ALU ops before 'trap_here' must commit,
# nothing after it may commit (verified by the RTL-vs-ISS trace comparison).
#include "riscv_test.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN                    # zeroes x1..x31 (register file is not reset)
    li   x5, 0x1234
    la   x10, data
    sw   x5, 0(x10)          # older store: must complete
    addi x6, x5, 1           # older ALU op: must commit
trap_here:
    lw   x7, 2(x10)
    li   x31, 1              # younger: must NOT commit
    sw   x31, 4(x10)         # younger store: must NOT reach memory
    ecall
    .data
data: .word 0, 0, 0, 0
