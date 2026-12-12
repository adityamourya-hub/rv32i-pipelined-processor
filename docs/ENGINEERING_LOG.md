# Engineering log — RV32I pipeline

## Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | Synchronous-read BRAM for IMEM/DMEM; `imem_addr = pc_next` | block-RAM inference on Artix-7; the fetch result lines up with `pc_f` |
| D2 | Resolve all control transfers in EX, static not-taken | uniform, with forwarded operands; 2-cycle penalty (measured mean CPI 1.11 on rv32ui) |
| D3 | Exceptions halt precisely instead of trapping | Zicsr / privileged architecture out of scope; still gives precise, testable behaviour and pass/fail signalling |
| D4 | Python ISS as the golden model plus RVFI-style trace | catches skipped, duplicated or wrong-path commits that end-of-test signatures can miss |
| D5 | Official riscv-tests with a replacement environment header | test sources stay unmodified; only the CSR/trap setup is removed |

## Bugs and corrections

| # | Found by | What happened | Root cause | Fix / confirmation |
|---|---|---|---|---|
| T1 | first `add` run | "X in retirement record" on every instruction, but the printed fields had no X | **Icarus 12 bug** — `$isunknown()` of a concatenation returns 1 (reproduced in a 3-line test) | X detection via reduction-XOR `=== 1'bx`; noted in the testbench |
| T2 | Icarus 12 | `parameter string`, `inside` not supported | tool subset | untyped string parameters; explicit compares |
| T3 | trap tests | register mismatch only on registers the test never wrote | the register file isn't reset (legal per ISA) — RTL holds X, the ISS assumes 0 | trap tests now use `RVTEST_CODE_BEGIN` (zeroes x1–x31), like all other programs |
| S1 | C demo | demo reported 1 failed self-check while the printed primes and Fibonacci numbers were right | **software bug** — my expected constant for `(uint32_t)-1234567 * 3` was 0xFFC77BAF; the correct value is 0xFFC77C6B (checked in Python). The hardware computed the right value | constant corrected; demo PASS |
| G1 | random generator | link error `%pcrel_lo` | the `%pcrel_lo` label has to sit on the AUIPC | use the `la` pseudo-op |
| G2 | generator review | label slot accounting for the 2-instruction `la` could orphan a pending label | off-by-one in the slot bookkeeping | fixed, plus `assert not pending`; all 30 seeds regenerated, PASS |
| C1 | coverage review | `mul` counted as `add` in the coverage classifier | classifier ignored funct7 legality | classifier now mirrors decoder legality |
| D3 | **mutation testing** | M3 (remove IF/ID flush on redirect) survived | a redundant `!redirect` gate in the IF/ID register duplicated the hazard unit's flush, so a broken hazard unit would be invisible | removed the duplicate — squash has a single owner; M3 now killed, regression 12/12 |
| F1 | figure script | pipeline chart showed the wrong cycle | trace column index off by one (`stall` vs `flush`) | fixed; chart verified against the raw trace |

## Where it stands

- 89/89 programs PASS, all ISS-matched except the timing-dependent C demo.
  The 40 official tests passed on the first RTL run.
- 60/60 coverage bins; 10/10 mutants killed.
- **Still open:** Vivado timing/Fmax, board run, riscv-arch-test under RISCOF
  (needs Sail/Spike).
