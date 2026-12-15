# RV32I five-stage pipelined RISC-V processor

<!-- portfolio-context -->
**Research track — Compute.** Processor microarchitecture and differential instruction-level verification. [Research index](https://github.com/adityamourya-hub).
<!-- /portfolio-context -->


A textbook **IF → ID → EX → MEM → WB** in-order RV32I core: full forwarding,
a dedicated hazard unit, precise exceptions, block-RAM memories, a small SoC
(LEDs, UART, cycle counter) and an Arty A7-35T top level. It runs **all 40
official `riscv-tests` rv32ui tests**, 15 directed pipeline/trap tests, 30
constrained-random programs and a compiled C program. Everything except the
timing-dependent C demo is checked **instruction by instruction** against an
independent Python instruction-set simulator.

**Start here:** [Simulation demo](#demo-a-fresh-run-start-to-finish) · [Verification results](#what-actually-ran) · [Architecture](#architecture)

For students and RTL developers studying pipelined RISC-V implementations, this repository includes an independent reference simulator, hazard tests and reproducible waveforms. Hardware execution and Vivado timing are not yet validated.

![Architecture](docs/figures/p2_architecture.png)

## Demo: a fresh run, start to finish

Everything in this section was produced by cloning the repo onto a clean Ubuntu 24.04
machine (Icarus Verilog 12.0, Verilator 5.020, Yosys 0.33, riscv64-unknown-elf-gcc 13.2)
on 2026-12-12 and running it. These are **simulation results**; no Arty A7 board was
connected for this capture.

**A C program compiled with GCC and executed by the core.** The text is what the SoC's
UART transmitted in simulation (the greeting string is hard-coded in the C source).

![C program running on the core](docs/demo/c_program_on_core.png)

**Full regression: 89 programs (40 official riscv-tests, 15 directed, 30 random, C demo, resets), coverage, synthesis**

![Regression run](docs/demo/regression_run.png)

**Pipeline waveform (`hazard_load_use` test).** Each row is the PC held in one stage.
At ~405 ns a load-use hazard raises `stall_f`/`stall_d` for one cycle (PC `90`/`94`
held, a bubble enters EX), then `fwd_a`/`fwd_b` switch to the MEM/WB forwarding paths.

![Pipeline waveform](docs/demo/pipeline_waveform.png)

Reproduce all three images with `bash scripts/demo/make_demo.sh`.

<!-- Hardware slot: add a photo of the Arty A7-35T running the bitstream and a
     serial-terminal capture of the same UART text (e.g. docs/demo/arty_uart.jpg) here. -->

## What actually ran

| Item | Status | Evidence |
|---|---|---|
| Verilator `-Wall` lint (core, SoC, board top) | PASS | `results/logs/lint.log` |
| **Official riscv-tests rv32ui** (40 tests, unmodified sources) | 40/40 PASS + ISS lock-step match | `results/test_results.txt` |
| Directed pipeline / trap tests | 15/15 PASS + ISS match | `programs/directed/` |
| Constrained-random programs (30 seeds × 400 instr.) | 30/30 PASS + ISS match | `programs/random/` |
| C demo (libgcc soft mul/div, UART output) | PASS (`RESULT: PASS` printed) | `results/demo_uart_output.txt` |
| Reset mid-execution (3 programs) | PASS + ISS match after restart | regression |
| Board top with real 115200-baud UART timing (MMCM model) | PASS | `results/logs/tb_arty_top.log` |
| Functional coverage (instructions, hazards, flushes, traps) | 60/60 bins | `results/coverage_report.txt` |
| Fault injection: 10 deliberate pipeline bugs | 10/10 caught | `results/mutation_report.txt` |
| Artix-7 resource estimate (Yosys `synth_xilinx`) | ran | `results/yosys/` |
| riscv-arch-test (RISCOF compliance) | **not run** — needs a Sail/Spike reference model | — |
| **Vivado P&R, Fmax, critical paths, bitstream** | **not run** — Vivado wasn't available | `vivado/build.tcl` |
| **On-board execution** | **not done** — no board | — |

---

## The goal

A real 32-bit RISC-V core that executes unmodified RV32I machine code. It has
to handle data and control hazards correctly — never duplicate, skip or
wrongly commit an instruction across stalls and flushes — and prove it
against an independent reference, not just "looks right".

Scope:

- Five-stage pipeline: 32-bit datapath, 32 GPRs (x0 hard-wired to 0),
  immediate generation, decoder, ALU, branch logic, pipeline registers.
- Hazard unit (RAW, load-use, stalls, flushes, branches, jumps) and a
  forwarding unit (EX/MEM→EX and MEM/WB→EX, correct priority).
- The complete RV32I base ISA, with strict illegal-instruction detection.
- Verification: every instruction, hazard, flush, reset and illegal case,
  plus the official test suite, a reference ISS, a scoreboard, regression
  scripts and coverage.
- FPGA-ready SoC: block RAMs, UART debug, status LEDs, Vivado scripts and XDC.

## Architecture

- **Memories:** synchronous-read block RAM. The core drives
  `imem_addr = next PC`, so the instruction for `pc_f` comes back the same
  cycle. DMEM read data returns in WB.
- **Modified Harvard:** IMEM and DMEM are separate BRAMs, both initialized
  from the same linked image at 0x0.
- **Control hazards:** static not-taken prediction; branches, JAL and JALR
  resolve in EX. A taken branch costs 2 cycles and the two younger
  instructions get squashed.
- **Data hazards:**
  - forwarding EX/MEM→EX (highest priority), then MEM/WB→EX;
  - register-file write-through for WB→ID;
  - a one-cycle load-use interlock, then the load value forwards from MEM/WB.
- **Exceptions:** illegal instruction, ECALL, EBREAK, misaligned fetch and
  misaligned load/store are detected in EX and **halt the core precisely** —
  older instructions complete, younger ones are squashed. Zicsr and the
  privileged architecture are out of scope, so there are no trap vectors.
- **Retirement interface:** RVFI-style signals from WB (`rvfi_pc`,
  `rvfi_insn`, `rvfi_rd`, `rvfi_rd_wdata`, `rvfi_mem_*`, `rvfi_trap`), used by
  the testbench and its scoreboard.

```mermaid
flowchart LR
  IF[IF<br/>PC · IMEM] --> R1[IF/ID] --> ID[ID<br/>decode · regfile · imm] --> R2[ID/EX] --> EX[EX<br/>ALU · branch · targets] --> R3[EX/MEM] --> MEM[MEM<br/>DMEM · store align] --> R4[MEM/WB] --> WB[WB<br/>load align · write]
  HZ{{hazard unit}} -. stall .-> IF
  HZ -. flush / bubble .-> R1
  HZ -. bubble .-> R2
  EX -. redirect / trap .-> HZ
  FW{{forwarding unit}} -. select .-> EX
  R3 -- "EX/MEM → EX" --> EX
  R4 -- "MEM/WB → EX" --> EX
  WB -- "write-through" --> ID
```

## Design notes

| Decision | Why |
|---|---|
| Branch/jump resolution in EX | uniform handling of BEQ…BGEU, JAL and JALR; forwarded operands available; accepted the 2-cycle penalty |
| Forwarding priority EX/MEM > MEM/WB > regfile | the youngest producer is the architecturally correct value (checked by `forward_priority.S` and mutation M1) |
| Register-file write-through | removes the distance-3 hazard without a stall (`hazard_raw.S` and M4) |
| Load data only in WB (sync BRAM) | block-RAM friendly; costs exactly one load-use bubble |
| Exceptions detected in EX, halt at WB | precise — no older instruction lost, no younger one commits (7 trap tests + the ISS trace) |
| Strict decoder | M-ext, CSR, FENCE.I, MRET/WFI, compressed and all-zero words are illegal, so a test can never silently "pass" on an unsupported instruction |
| One owner for squash logic (hazard unit) | mutation testing showed a redundant guard was masking bugs; removed it (engineering log D3) |

## Hierarchy

```
arty_rv32i_top          MMCM 100->50 MHz, reset sync, LEDs     rtl/arty_rv32i_top.sv
└── rv32i_soc           core + memories + MMIO                 rtl/rv32i_soc.sv
    ├── rv32i_core      5-stage pipeline                       rtl/rv32i_core.sv
    │   ├── rv32i_decoder        strict RV32I decode           rtl/rv32i_decoder.sv
    │   ├── rv32i_immgen, rv32i_alu, rv32i_branch, rv32i_regfile,
    │   │   rv32i_store_align, rv32i_load_align                rtl/rv32i_units.sv
    │   ├── rv32i_hazard_unit, rv32i_forward_unit              rtl/rv32i_hazard.sv
    ├── rv32i_imem, rv32i_dmem (BRAM, $readmemh init)          rtl/rv32i_mem.sv
    └── uart_tx_lite    115200 8-N-1 debug TX                  rtl/rv32i_mem.sv
rv32i_defs.svh          shared encodings                       rtl/rv32i_defs.svh
```

## Core ports (rv32i_core)

| Port | Dir | Description |
|---|---|---|
| `clk`, `rst_n` | in | clock, asynchronous active-low reset |
| `imem_addr[31:0]` / `imem_rdata[31:0]` | out/in | instruction BRAM (registered read of `imem_addr`) |
| `dmem_addr, dmem_re, dmem_we, dmem_wstrb[3:0], dmem_wdata` / `dmem_rdata` | out/in | data BRAM; read data valid one cycle later |
| `halted, trap_cause[2:0], trap_pc, trap_instr` | out | 1 ECALL, 2 EBREAK, 3 illegal, 4 misaligned fetch, 5 misaligned load, 6 misaligned store |
| `rvfi_*` | out | retirement record of each instruction leaving WB |
| `ev_load_use, ev_redirect, ev_fwd_a/b, ev_ex_valid` | out | performance / coverage events |

SoC MMIO: `0x8000_0000` LED (W), `0x8000_0004` UART TX (W byte / R busy),
`0x8000_0008` TOHOST (W), `0x8000_000C` cycle counter (R).

## Data flow

Fetch at `pc_next` → IF/ID → decode, register read and immediate → ID/EX →
forwarding muxes → ALU, branch compare and targets (redirect or trap decided
here) → EX/MEM → DMEM address and strobes → MEM/WB → load alignment,
register write and retirement record.

![Pipeline chart](docs/figures/p2_pipeline_chart.png)

## Clocking and reset

Single clock domain. On the Arty, an MMCM makes a **50 MHz** core clock — a
conservative starting point to raise once Vivado reports positive slack.
Reset is asserted asynchronously and released synchronously. After reset the
core spends one warm-up cycle on the first fetch, then executes from
`RESET_PC = 0x0`. The register file isn't reset (legal per the ISA), so the
start-up code zeroes x1–x31.

## Timing

- Expected critical paths, **to be confirmed by Vivado**:
  - MEM/WB load data (BRAM clock-to-out) → load align → forward mux → ALU → EX/MEM;
  - EX forward mux → branch compare → redirect → `pc_next` → IMEM address.
- `vivado/build.tcl` reports WNS, the critical paths, and an Fmax estimate
  `1000/(20 − WNS)` MHz.
- **No Fmax is claimed here.**

## Verification

1. **Reference ISS** (`verification/rv32i_iss.py`): an independent
   architectural model with the same Harvard memory map and halt-on-exception
   contract.
2. **Lock-step scoreboard** (`verification/compare_trace.py`): every retired
   instruction must match on pc, insn, next-pc, trap, rd, rd value, memory
   address, masks and store data. Final x1–x31 and all 16 KiB of DMEM must
   match too.
3. **Testbench invariants** (`testbench/tb_rv32i.sv`):
   - each retired PC equals the previous instruction's next-PC (no skip,
     duplicate or wrong-path commit);
   - no X in any retirement field;
   - nothing retires after the halt.
4. **Suites:** official riscv-tests (self-checking via `gp`), directed hazard
   and trap tests, constrained-random programs, a compiled C program, and
   mid-run reset.
5. **Functional coverage:** 41 instruction classes, 13
   hazard/control/memory events and 6 halt causes, merged across runs.
6. **Fault injection:** 10 realistic pipeline bugs, each required to be
   caught.

Details in `docs/VERIFICATION.md`.

## Tests

| Requirement | Tests |
|---|---|
| Every RV32I instruction | 40 rv32ui tests (one or more per instruction); coverage shows all 37 + FENCE/ECALL/EBREAK retired |
| RAW hazards, distance 1–4, rs1/rs2 | `hazard_raw.S`, rv32ui `*_SRC*_BYPASS` cases, random |
| Load-use (ALU, store data, store address, branch, JALR, load address) | `hazard_load_use.S` |
| Forwarding priority / back-to-back writes to the same rd | `forward_priority.S` (incl. ALU-vs-load priority) |
| Branch / jump flushing, wrong-path squash | `branch_flush.S` (poison register + store canary), `illegal_in_shadow.S` |
| x0 semantics (no forwarding of x0) | `x0_semantics.S` |
| Sub-word load/store, store→load same word | `mem_subword.S`, rv32ui `lb..sw`, `ld_st`, `st_ld` |
| Illegal instructions (MUL, CSR, 0x00000000), EBREAK, misaligned fetch/load/store | 7 `trap_*.S` tests (precise halt checked against the ISS) |
| Reset | `+RESET_AT` on 3 programs (pipeline cleared, restart matches ISS) |
| Real compiled code | `programs/demo/demo.c` (sieve, Fibonacci, signed div/mod via libgcc) |

![CPI](docs/figures/p2_cpi_rv32ui.png)
![Coverage](docs/figures/p2_hazard_coverage.png)

## Toolchain

| Tool | Version used | Purpose |
|---|---|---|
| Icarus Verilog | 12.0 | simulation (`-g2012`) |
| Verilator | 5.020 | lint |
| RISC-V GCC (`riscv64-unknown-elf-gcc`, rv32i/ilp32 multilib) | 13.2 | test and demo programs |
| Python | 3.13 | ISS, scoreboard, random generator, coverage, figures (`matplotlib`) |
| Yosys | 0.33 | open-source Artix-7 estimate |
| riscv-tests | `61d7d48` (pinned) | official ISA tests (`scripts/fetch_deps.sh`) |
| Vivado | — | synthesis / P&R / bitstream (**not run here**) |

## Running it

```bash
# Linux
sudo apt install iverilog verilator yosys gcc-riscv64-unknown-elf python3
# macOS
brew install icarus-verilog verilator yosys python && brew tap riscv-software-src/riscv && brew install riscv-tools

scripts/fetch_deps.sh                         # clones riscv-tests (pinned) into third_party/
scripts/run_regression.sh                     # everything -> results/regression_summary.txt
scripts/run_regression.sh --mutation          # + fault injection

# one program, RTL + ISS + comparison
(cd programs && make RVTESTS=../third_party/riscv-tests rv32ui)
scripts/run_test.sh rv32ui add
scripts/run_test.sh directed trap_illegal_mul +MODE=trap +EXPECT_CAUSE=3
scripts/run_test.sh random rand_07 +RESET_AT=150
python3 verification/gen_random_test.py --seed 99 --count 1000 --out programs/random/rand_99.S
python3 scripts/make_figures.py
```

## Synthesis

```bash
scripts/yosys_synth_xc7.sh                    # open-source estimate
scripts/vivado_build.sh                       # Vivado: demo image baked into BRAM, reports + bitstream
```

## FPGA bring-up (Arty A7-35T)

1. `scripts/vivado_build.sh`, then `vivado -mode batch -source vivado/program.tcl`.
2. Open a terminal at 115200 8-N-1 on the Arty's USB-UART and press the C2
   reset button.
3. Expected output — this is what `tb_arty_top` produces in simulation:

```
RV32I 5-stage pipeline: hello from Arty A7
primes: 2 3 5 7 11 13 17 19 23 29 31 37 41 43 47
fib: 0 1 1 2 3 5 8 13 21 34 55 89
cycles: 22336
RESULT: PASS
```

`led0_g` lights on PASS, `led0_r` on a failure or trap, `led1_b` is the
heartbeat and `led[3:0]` shows the program's LED register.

## Results

| Metric | Value |
|---|---|
| Programs executed | **89 / 89 PASS** (40 official, 15 directed, 30 random, demo, 3 reset) |
| Instruction-weighted mean CPI, rv32ui suite | **1.11** (1.02–1.28 per test) |
| Demo program | 15,873 instructions in 28,100 cycles (CPI 1.77: UART busy-wait polling) |
| Functional coverage | 60/60 bins (e.g. 3,886 load-use stalls, 1,011 double-write priority cases, 5,345 taken-branch flushes) |
| Fault injection | 10/10 mutants killed |
| Board top (Yosys, XC7A35T) | ~1,553 LUT (7.5 %) incl. 48 LUTRAM for the register file, 559 FF (1.3 %), 8 RAMB36 (16 %: 16 KiB IMEM + 16 KiB DMEM), 0 DSP |

![Utilization](docs/figures/p2_utilization.png)

## Known limitations

- RV32I only: no M, C, Zicsr or Zifencei. Exceptions halt instead of
  trapping to a handler (no `mtvec`, `mepc` or `mcause`).
- Modified Harvard: stores don't update IMEM, so no self-modifying code.
  That's why riscv-tests `fence_i` is excluded. `ma_data` is excluded
  because misaligned accesses trap.
- No Vivado implementation, Fmax or bitstream, and no board run.
- The official compliance suite (riscv-arch-test via RISCOF) wasn't run — it
  needs a Sail or Spike reference.
- 16 KiB memories; addresses wrap modulo the memory size.

## Future work

- Zicsr with M-mode trap handling (mtvec/mepc/mcause), then run
  `riscv-arch-test` under RISCOF.
- M extension (multi-cycle multiplier / divider); a branch predictor (BTB +
  2-bit counters) to recover the 2-cycle penalty.
- Resolve JAL in ID (1 cycle) and add a WB→MEM store-data bypass to remove
  the load→store stall.
- An instruction and data cache with an AXI4-Lite or Wishbone bus.
- Close timing in Vivado, then report the real Fmax and critical paths; run
  on the Arty.

---

Verification details: `docs/VERIFICATION.md` · Engineering log:
`docs/ENGINEERING_LOG.md` · License: MIT
