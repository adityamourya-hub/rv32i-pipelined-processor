/* Linker script for the rv32i_pipeline SoC: one 16 KiB image at 0x0 that is
   loaded into BOTH the instruction and the data block RAM (modified Harvard). */
OUTPUT_ARCH("riscv")
ENTRY(_start)
MEMORY { MEM (rwx) : ORIGIN = 0x00000000, LENGTH = 16K }
SECTIONS
{
  .text.init : { *(.text.init) }                     > MEM
  .text      : { *(.text .text.*) }                  > MEM
  .rodata    : { *(.rodata .rodata.* .srodata*) }    > MEM
  .data      : { *(.data .data.* .sdata*) }          > MEM
  .bss       : { __bss_start = .; *(.bss .bss.* .sbss* COMMON); __bss_end = .; } > MEM
  . = ALIGN(16);
  _end = .;
  __stack_top = ORIGIN(MEM) + LENGTH(MEM);
}
