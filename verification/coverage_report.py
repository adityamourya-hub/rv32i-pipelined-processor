#!/usr/bin/env python3
"""
coverage_report.py -- Merge functional-coverage counters (sim/*/*.cov written by
tb_rv32i.sv) into one report with explicit bins and a hit/miss verdict.

Bins: 40 retired-instruction classes (37 RV32I + FENCE/ECALL/EBREAK), the
illegal-instruction class, 13 hazard/control/memory events and the 6 halt
causes. A bin is covered when its merged count is >= 1.
"""
import collections
import glob
import os
import sys

INSN = ["lui", "auipc", "jal", "jalr", "beq", "bne", "blt", "bge", "bltu", "bgeu", "lb", "lh",
        "lw", "lbu", "lhu", "sb", "sh", "sw", "addi", "slti", "sltiu", "xori", "ori", "andi",
        "slli", "srli", "srai", "add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or",
        "and", "fence", "ecall", "ebreak", "illegal"]
EVENTS = ["haz_load_use_stall", "haz_fwd_rs1_from_mem", "haz_fwd_rs1_from_wb",
          "haz_fwd_rs2_from_mem", "haz_fwd_rs2_from_wb", "haz_fwd_priority_double_write",
          "haz_regfile_wb_id_bypass", "ctl_branch_taken_flush", "ctl_branch_not_taken",
          "ctl_jal_flush", "ctl_jalr_flush", "mem_load_after_store_same_word",
          "arch_x0_write_attempt"]
CAUSES = {1: "ecall", 2: "ebreak", 3: "illegal", 4: "misaligned_fetch",
          5: "misaligned_load", 6: "misaligned_store"}


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "sim"
    out = sys.argv[2] if len(sys.argv) > 2 else "results/coverage_report.txt"
    tot = collections.Counter()
    files = sorted(glob.glob(os.path.join(root, "*", "*.cov")))
    for f in files:
        for ln in open(f):
            if "=" in ln:
                k, v = ln.strip().split("=")
                tot[k] += int(v)
    lines = [f"RV32I functional coverage -- merged from {len(files)} test runs", "=" * 64]
    hit = total = 0

    def row(name, count):
        nonlocal hit, total
        total += 1
        hit += count > 0
        lines.append(f"  {'HIT ' if count else 'MISS'} {name:<36} {count:>8}")

    lines.append("[retired instruction classes]")
    for m in INSN:
        row("insn." + m, tot["insn_" + m])
    lines.append("[hazards / control / memory events]")
    for e in EVENTS:
        row(e, tot[e])
    lines.append("[halt causes]")
    for c, n in CAUSES.items():
        row(f"halt.{n}", tot[f"trap_cause_{c}"])
    lines.append("=" * 64)
    lines.append(f"bins covered: {hit}/{total} ({100.0 * hit / total:.1f} %)")
    txt = "\n".join(lines)
    print(txt)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, "w").write(txt + "\n")
    return 0 if hit == total else 1


if __name__ == "__main__":
    sys.exit(main())
