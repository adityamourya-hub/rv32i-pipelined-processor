# Verification — RV32I pipeline

## Flow per program

```
programs/<suite>/<name>.S|.c --GCC--> .elf --objcopy--> .bin --bin2hex--> .hex
           .hex --> tb_rv32i (RTL) --> rtl.trace, rtl.regs, rtl.dmem, .cov, verdict
           .bin --> rv32i_iss.py   --> iss.trace, iss.regs, iss.dmem
compare_trace.py: trace line-by-line + regs + whole DMEM  -> PASS/FAIL
```

`scripts/run_test.sh <suite> <name> [plusargs]` does all of this. A program
passes only if **both** the testbench verdict and the ISS comparison pass. The
C demo reads timing-dependent MMIO (the UART busy flag and the cycle
counter), so it's checked by its UART output and TOHOST instead of lock-step
comparison.

## Trace format (one line per retired instruction)

`pc insn pc_next trap rd rd_wdata mem_addr rmask wmask wdata`, all hex except
`trap` and `rd`. Stores report lane-aligned data masked by the byte strobes.
Trap entries carry zeros after the trap flag.

## Official riscv-tests (rv32ui)

- Source: `riscv-software-src/riscv-tests`, pinned commit `61d7d48`. The test
  files are unmodified; only the environment header is replaced
  (`programs/env/riscv_test.h`).
- The environment zeroes x1–x31, does no CSR setup, and reports through ECALL
  with `gp = 1` (pass) or `gp = (n << 1) | 1` (fail in case n) — same
  convention as upstream.
- 40 of 42 rv32ui tests run. **Excluded:** `fence_i` (Zifencei,
  self-modifying code) and `ma_data` (misaligned data; this core traps on
  misaligned accesses).
- These are the official ISA *unit* tests, **not** the RISCOF compliance
  suite (`riscv-arch-test`), which needs a Sail or Spike reference model. Any
  claim of "compliance" would require that run.

## Directed tests (`programs/directed/`)

| Test | Focus |
|---|---|
| `hazard_raw` | RAW at distance 1–4 on rs1/rs2, long chains, LUI/AUIPC producers |
| `hazard_load_use` | load followed by ALU rs1/rs2, store data, store address, branch, JALR base, load address |
| `forward_priority` | two or three in-flight writers of the same rd; ALU-vs-load priority; store-data and branch-operand priority |
| `branch_flush` | wrong-path writes to a poison register and stores to a canary must never commit; back-to-back taken; JAL/JALR link values; `jalr rd == rs1` |
| `x0_semantics` | writes to x0 in every format; x0 never forwarded at distance 1, 2 or 3 |
| `mem_subword` | SB/SH at every offset; LB/LBU/LH/LHU sign and zero extension; store→load same word |
| `fence_nop` | FENCE variants execute as no-ops |
| `illegal_in_shadow` | illegal, ECALL, EBREAK and misaligned load on the wrong path are squashed, not trapped |
| `trap_illegal_mul`, `trap_illegal_csr`, `trap_illegal_zero` | precise halt with cause 3 |
| `trap_ebreak` | cause 2 |
| `trap_misaligned_load/store/jump` | causes 5, 6, 4 |

Each trap test checks the halt cause and PC (from the `trap_here` symbol).
The ISS comparison then proves the older store and ALU operation committed
and the younger ones didn't.

## Constrained-random programs

`verification/gen_random_test.py`:

- uses an 8-register working set, so hazards happen at every distance;
- generates all ALU/immediate ops plus LUI/AUIPC, and all load/store widths at
  aligned random offsets;
- includes forward branches with all six conditions, JAL and JALR skipping
  1–3 instructions, and bounded backward loops.

The regression generates seeds 1–30 with 400 instructions each. Any seed or
length can be generated on demand.

## Reset

`+RESET_AT=<cycle>` asserts reset mid-run, checks that every pipeline stage is
invalid and PC = 0, restores the DMEM image (power-on equivalent), and
restarts the trace. The complete post-reset trace must still match the ISS.

## Coverage bins (`results/coverage_report.txt`)

- 41 retired-instruction classes (classification is legality-aware).
- 13 events: load-use stall, the four forwarding paths, double-write
  priority, WB→ID bypass, taken-branch flush, branch not taken, JAL and JALR
  flushes, load-after-store to the same word, and x0 write attempts.
- 6 halt causes.

Result: 60/60 bins hit.

## Fault injection (`scripts/mutation_check.py`)

| Mutant | Caught by |
|---|---|
| M1 forwarding priority inverted | `forward_priority` |
| M2 load-use interlock removed | `hazard_load_use` |
| M3 no IF/ID flush on redirect | `branch_flush` |
| M4 regfile write-through removed | `hazard_raw` |
| M5 x0 forwarded | `x0_semantics` |
| M6 SRA behaves as SRL | rv32ui `sra` |
| M7 SB always lane 0 | rv32ui `sb` |
| M8 trapping store writes memory | `trap_misaligned_store` (DMEM compare) |
| M9 decoder accepts MUL | `trap_illegal_mul` |
| M10 BLTU signed | rv32ui `bltu` |

M3 initially **survived** because a redundant squash guard was masking it.
That guard is gone now (engineering log D3), and all 10 mutants are killed.
