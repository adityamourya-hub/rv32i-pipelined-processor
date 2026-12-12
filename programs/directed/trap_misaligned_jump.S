# trap_misaligned_jump.S -- JALR to a target that is not 4-byte aligned
# EXPECT_CAUSE: 4
# Precise-halt check: the older store/ALU ops before 'trap_here' must commit,
# nothing after it may commit (verified by the RTL-vs-ISS trace comparison).
#include "riscv_test.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN                    # zeroes x1..x31 (register file is not reset)
    li   x5, 0x1234
    la   x10, data
    sw   x5, 0(x10)          # older store: must complete
    addi x6, x5, 1           # older ALU op: must commit
    la   x8, target
    addi x8, x8, 2
trap_here:
    jalr x1, 0(x8)
target:
    nop
    li   x31, 1              # younger: must NOT commit
    sw   x31, 4(x10)         # younger store: must NOT reach memory
    ecall
    .data
data: .word 0, 0, 0, 0
