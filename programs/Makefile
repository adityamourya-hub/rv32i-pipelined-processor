# =============================================================================
# programs/Makefile -- build test programs for the rv32i_pipeline SoC
#   make            all suites (riscv-tests rv32ui, directed, random, demo)
#   make rv32ui     official riscv-tests ISA unit tests (needs third_party/, see
#                   common/scripts/fetch_deps.sh)
# Each program produces build/<suite>/<name>.{elf,bin,hex,dump,sym}
# Toolchain: any RISC-V GCC with rv32i/ilp32 multilib (riscv64-unknown-elf-gcc ok)
# =============================================================================
RISCV_PREFIX ?= riscv64-unknown-elf-
CC      := $(RISCV_PREFIX)gcc
OBJCOPY := $(RISCV_PREFIX)objcopy
OBJDUMP := $(RISCV_PREFIX)objdump
NM      := $(RISCV_PREFIX)nm
ARCH    := -march=rv32i -mabi=ilp32
RVTESTS ?= $(firstword $(wildcard ../third_party/riscv-tests ../../third_party/riscv-tests))
B       := build
MEMW    := 4096

ASFLAGS := $(ARCH) -Wl,--no-warn-rwx-segments -static -nostdlib -nostartfiles -T env/link.ld -Ienv -I$(RVTESTS)/isa/macros/scalar
CFLAGS  := $(ARCH) -Wl,--no-warn-rwx-segments -static -nostdlib -nostartfiles -ffreestanding -O2 -Wall -T env/link.ld -Ienv

# Official RV32I ISA tests. Excluded (documented in docs/VERIFICATION.md):
#   fence_i  -- Zifencei / self-modifying code (not RV32I; Harvard memories)
#   ma_data  -- misaligned data accesses (core traps on misaligned, no handler)
RV32UI  := add addi and andi auipc beq bge bgeu blt bltu bne jal jalr \
           lb lbu lh lhu lui lw or ori sb sh simple sll slli slt slti sltiu \
           sltu sra srai srl srli sub sw xor xori ld_st st_ld
DIRECTED := $(basename $(notdir $(wildcard directed/*.S)))
RANDOM   := $(basename $(notdir $(wildcard random/*.S)))

all: rv32ui directed random demo
rv32ui:   $(addprefix $(B)/rv32ui/,$(addsuffix .hex,$(RV32UI)))
directed: $(addprefix $(B)/directed/,$(addsuffix .hex,$(DIRECTED)))
random:   $(addprefix $(B)/random/,$(addsuffix .hex,$(RANDOM)))
demo:     $(B)/demo/demo.hex

$(B)/rv32ui/%.elf: $(RVTESTS)/isa/rv32ui/%.S env/riscv_test.h env/link.ld
	@mkdir -p $(@D); $(CC) $(ASFLAGS) -o $@ $<
$(B)/directed/%.elf: directed/%.S env/riscv_test.h env/link.ld
	@mkdir -p $(@D); $(CC) $(ASFLAGS) -o $@ $<
$(B)/random/%.elf: random/%.S env/link.ld
	@mkdir -p $(@D); $(CC) $(ASFLAGS) -o $@ $<
$(B)/demo/demo.elf: env/crt0.S demo/demo.c env/link.ld
	@mkdir -p $(@D); $(CC) $(CFLAGS) -o $@ env/crt0.S demo/demo.c -lgcc

%.bin: %.elf
	$(OBJCOPY) -O binary $< $@
%.hex: %.bin
	python3 ../scripts/bin2hex.py $< $@ $(MEMW)
	$(OBJDUMP) -d -M no-aliases,numeric $(<:.bin=.elf) > $(@:.hex=.dump)
	$(NM) -n $(<:.bin=.elf) > $(@:.hex=.sym)

clean:
	rm -rf $(B)
.PHONY: all rv32ui directed random demo clean
.SECONDARY:
