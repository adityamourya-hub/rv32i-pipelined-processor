# crt0.S -- C runtime start-up for the rv32i_pipeline SoC (demo programs).
# Zeroes registers and .bss, sets sp, calls main(), then reports main's return
# value through TOHOST (0 -> 1 = PASS) and halts with ECALL.
    .section .text.init
    .globl _start
_start:
    li x1, 0;  li x3, 0;  li x4, 0;  li x5, 0;  li x6, 0;  li x7, 0
    li x8, 0;  li x9, 0;  li x10, 0; li x11, 0; li x12, 0; li x13, 0
    li x14, 0; li x15, 0; li x16, 0; li x17, 0; li x18, 0; li x19, 0
    li x20, 0; li x21, 0; li x22, 0; li x23, 0; li x24, 0; li x25, 0
    li x26, 0; li x27, 0; li x28, 0; li x29, 0; li x30, 0; li x31, 0
    la   sp, __stack_top
    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:  call main
    # tohost = (ret == 0) ? 1 : (ret << 1) | 1
    li   t0, 0x80000008
    beqz a0, 3f
    slli a0, a0, 1
    ori  a0, a0, 1
    sw   a0, 0(t0)
    j    4f
3:  li   t1, 1
    sw   t1, 0(t0)
4:  mv   gp, a0
    beqz a0, 5f
    j    6f
5:  li   gp, 1
6:  ecall
