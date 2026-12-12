#!/usr/bin/env python3
"""
mutation_check.py -- fault-injection check of the verification.

Each mutant copies rtl/ to a scratch dir, plants one realistic pipeline bug,
recompiles tb_rv32i, runs the program(s) that should expose it, and compares
against the ISS. A mutant has to be KILLED (TB verdict FAIL or ISS mismatch).
Run from the project root, after the programs are built:
  python3 scripts/mutation_check.py
"""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RTL = ["rv32i_decoder.sv", "rv32i_units.sv", "rv32i_hazard.sv", "rv32i_core.sv",
       "rv32i_mem.sv", "rv32i_soc.sv"]

# (name, file, original, mutated, [(suite, program, plusargs...)])
MUTANTS = [
    ("M1 forwarding priority inverted (WB before MEM)", "rv32i_hazard.sv",
     "assign fwd_a = m_hit1 ? FWD_MEM : w_hit1 ? FWD_WB : FWD_REG;",
     "assign fwd_a = w_hit1 ? FWD_WB : m_hit1 ? FWD_MEM : FWD_REG;", [("directed", "forward_priority")]),
    ("M2 load-use interlock removed", "rv32i_hazard.sv",
     "assign load_use = d_valid && e_valid && e_mem_read",
     "assign load_use = 1'b0 && d_valid && e_valid && e_mem_read", [("directed", "hazard_load_use")]),
    ("M3 no IF/ID flush on taken branch", "rv32i_hazard.sv",
     "assign flush_d  = redirect | stop;", "assign flush_d  = stop;", [("directed", "branch_flush")]),
    ("M4 regfile write-through bypass removed", "rv32i_units.sv",
     "(we && waddr == raddr1) ? wdata : regs[raddr1];", "regs[raddr1];", [("directed", "hazard_raw")]),
    ("M5 x0 forwarded from EX/MEM", "rv32i_hazard.sv",
     "wire m_hit1 = m_valid && m_reg_write && (m_rd != 5'd0) && (m_rd == e_rs1);",
     "wire m_hit1 = m_valid && m_reg_write && (m_rd == e_rs1);", [("directed", "x0_semantics")]),
    ("M6 SRA behaves as SRL", "rv32i_units.sv",
     "ALU_SRA:  y = $unsigned($signed(a) >>> b[4:0]);", "ALU_SRA:  y = a >> b[4:0];", [("rv32ui", "sra")]),
    ("M7 SB always writes byte lane 0", "rv32i_units.sv",
     "wstrb = 4'b0001 << addr_lo;", "wstrb = 4'b0001;", [("rv32ui", "sb")]),
    ("M8 trapping store still writes memory", "rv32i_core.sv",
     "m_mem_write <= e_mem_write && !trap_ex;", "m_mem_write <= e_mem_write;",
     [("directed", "trap_misaligned_store", "+MODE=trap", "+EXPECT_CAUSE=6")]),
    ("M9 decoder accepts M-extension (MUL as ADD)", "rv32i_decoder.sv",
     "illegal = !((funct7 == 7'b0000000) ||", "illegal = 1'b0 && !((funct7 == 7'b0000000) ||",
     [("directed", "trap_illegal_mul", "+MODE=trap", "+EXPECT_CAUSE=3")]),
    ("M10 BLTU uses a signed compare", "rv32i_units.sv",
     "3'b110:  take = (a <  b);", "3'b110:  take = ($signed(a) < $signed(b));", [("rv32ui", "bltu")]),
]


def run_one(rtl_dir, workdir, suite, prog, plus):
    vvp = os.path.join(workdir, "tb.vvp")
    if not os.path.exists(vvp):
        srcs = [os.path.join(ROOT, "testbench/tb_rv32i.sv")] + [os.path.join(rtl_dir, f) for f in RTL]
        c = subprocess.run(["iverilog", "-g2012", "-I", rtl_dir, "-o", vvp] + srcs,
                           capture_output=True, text=True)
        if c.returncode:
            return "COMPILE_ERROR"
    b = os.path.join(ROOT, "programs/build", suite, prog)
    trap_pc = []
    if any("MODE=trap" in p for p in plus):
        for ln in open(b + ".sym"):
            f = ln.split()
            if len(f) == 3 and f[2] == "trap_here":
                trap_pc = [f"+EXPECT_PC={f[0]}"]
    t = os.path.join(workdir, prog)
    r = subprocess.run(["vvp", "-n", vvp, f"+HEX={b}.hex", f"+TRACE={t}.rtl", f"+REGS={t}.rregs",
                        f"+DMEM={t}.rdmem", "+MAX_CYCLES=20000"] + list(plus) + trap_pc,
                       capture_output=True, text=True, timeout=600)
    if "PASS" not in r.stdout:
        return "FAIL(tb)"
    subprocess.run([sys.executable, os.path.join(ROOT, "verification/rv32i_iss.py"), b + ".bin",
                    "--trace", t + ".iss", "--regs", t + ".iregs", "--dmem", t + ".idmem"],
                   capture_output=True, text=True)
    c = subprocess.run([sys.executable, os.path.join(ROOT, "verification/compare_trace.py"),
                        "--rtl", t + ".rtl", "--iss", t + ".iss", "--rtl-regs", t + ".rregs",
                        "--iss-regs", t + ".iregs", "--rtl-dmem", t + ".rdmem", "--iss-dmem", t + ".idmem"],
                       capture_output=True, text=True)
    return "PASS" if c.returncode == 0 else "FAIL(iss-compare)"


def main():
    lines = ["mutation (fault-injection) report", "=" * 64]
    with tempfile.TemporaryDirectory() as w:
        base = [run_one(os.path.join(ROOT, "rtl"), w, *(t[:2]), t[2:]) for m in MUTANTS for t in m[4]]
    lines.append("baseline (unmutated RTL, all target programs): " +
                 ("PASS" if all(b == "PASS" for b in base) else f"FAIL {base}"))
    if not all(b == "PASS" for b in base):
        print("\n".join(lines)); return 1
    killed = 0
    for name, fname, a, b, tests in MUTANTS:
        with tempfile.TemporaryDirectory() as d:
            shutil.copytree(os.path.join(ROOT, "rtl"), os.path.join(d, "rtl"))
            p = os.path.join(d, "rtl", fname)
            src = open(p).read()
            if a not in src:
                lines.append(f"{name}: PATTERN NOT FOUND"); continue
            open(p, "w").write(src.replace(a, b, 1))
            res = [run_one(os.path.join(d, "rtl"), d, t[0], t[1], t[2:]) for t in tests]
        k = any(r != "PASS" for r in res)
        killed += k
        lines.append(f"{name:<50} {tests[0][0]}/{tests[0][1]:<22} -> {'KILLED' if k else 'SURVIVED'} {res}")
    lines += ["=" * 64, f"mutants killed: {killed}/{len(MUTANTS)}"]
    txt = "\n".join(lines)
    print(txt)
    os.makedirs(os.path.join(ROOT, "results"), exist_ok=True)
    open(os.path.join(ROOT, "results/mutation_report.txt"), "w").write(txt + "\n")
    return 0 if killed == len(MUTANTS) else 1


if __name__ == "__main__":
    sys.exit(main())
