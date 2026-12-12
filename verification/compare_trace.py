#!/usr/bin/env python3
"""
compare_trace.py -- Scoreboard: RTL retirement trace / final state vs. ISS.

  compare_trace.py --rtl rtl.trace --iss iss.trace
                   [--rtl-regs r.regs --iss-regs i.regs]
                   [--rtl-dmem r.dmem --iss-dmem i.dmem]

Every retired instruction must match field-by-field (pc, insn, next-pc, trap,
rd, rd value, memory address / masks / store data). Final architectural
registers and the whole data memory must also match. Prints
"TEST compare <name>: PASS|FAIL" and exits non-zero on mismatch.
"""
import argparse
import sys

FIELDS = ["pc", "insn", "pc_next", "trap", "rd", "rd_wdata", "mem_addr", "rmask", "wmask", "wdata"]


def lines(path):
    with open(path) as f:
        return [ln.split() for ln in f if ln.strip()]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl", required=True)
    ap.add_argument("--iss", required=True)
    ap.add_argument("--rtl-regs")
    ap.add_argument("--iss-regs")
    ap.add_argument("--rtl-dmem")
    ap.add_argument("--iss-dmem")
    ap.add_argument("--name", default="")
    a = ap.parse_args()
    errors = []
    r, i = lines(a.rtl), lines(a.iss)
    for n, (x, y) in enumerate(zip(r, i)):
        if x != y:
            diffs = [f"{f}: rtl={p} iss={q}" for f, p, q in zip(FIELDS, x, y) if p != q]
            errors.append(f"retire #{n} pc={y[0]}: " + "; ".join(diffs))
            break
    if len(r) != len(i):
        errors.append(f"retired instruction count rtl={len(r)} iss={len(i)}")
    if a.rtl_regs and a.iss_regs:
        rr, ir = lines(a.rtl_regs), lines(a.iss_regs)
        bad = [f"{p[0]} rtl={p[1]} iss={q[1]}" for p, q in zip(rr, ir) if p != q]
        if bad:
            errors.append("register mismatch: " + ", ".join(bad[:4]))
    if a.rtl_dmem and a.iss_dmem:
        rm, im = lines(a.rtl_dmem), lines(a.iss_dmem)
        bad = [k for k, (p, q) in enumerate(zip(rm, im)) if p != q]
        if bad:
            k = bad[0]
            errors.append(f"dmem mismatch at {len(bad)} words, first @0x{4*k:04x} rtl={rm[k][0]} iss={im[k][0]}")
    name = a.name or a.rtl
    for e in errors:
        print("  " + e)
    print(f"TEST compare {name}: {'PASS' if not errors else 'FAIL'} ({len(r)} retired)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
