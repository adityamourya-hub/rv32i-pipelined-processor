#!/usr/bin/env python3
"""
make_figures.py -- regenerate the README figures from real outputs.

  docs/figures/p2_architecture.png    5-stage pipeline, hazard + forwarding units
  docs/figures/p2_pipeline_chart.png  cycle-by-cycle stage occupancy recorded from RTL:
                                      load-use stall + JALR flush (hazard_load_use)
  docs/figures/p2_cpi_rv32ui.png      CPI of each official rv32ui test (RTL simulation)
  docs/figures/p2_hazard_coverage.png merged hazard/control coverage event counts
  docs/figures/p2_utilization.png     Yosys synth_xilinx resource estimate vs XC7A35T
Prerequisite: scripts/run_regression.sh (provides sim/ logs and coverage).
Run from the project root:
  python3 scripts/make_figures.py
"""
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for cand in (os.path.join(ROOT, "scripts"), os.path.join(ROOT, "..", "common", "scripts")):
    if os.path.isfile(os.path.join(cand, "figlib.py")):
        sys.path.insert(0, cand)
import figlib as fl  # noqa: E402
from figlib import AQUA, BLUE, GRID, ORANGE, TEXT, TEXT2, TINT, plt  # noqa: E402
from matplotlib.patches import Rectangle  # noqa: E402

FIG = os.path.join(ROOT, "docs", "figures")


def fig_architecture():
    d = fl.Diagram(13, 6.6, "RV32I five-stage pipeline (rv32i_core)")
    stages = [("IF", "Instruction fetch", "PC, IMEM (sync BRAM)"), ("ID", "Decode / reg read", "decoder, immgen, regfile"),
              ("EX", "Execute", "ALU, branch unit, targets"), ("MEM", "Memory", "DMEM (sync BRAM), store align"),
              ("WB", "Write back", "load align, regfile write")]
    x0, w, gap = 2, 19, 7
    for i, (k, t, s) in enumerate(stages):
        x = x0 + i * (w + gap)
        d.region(x - 1, 26, w + 2, 22, k, AQUA if k == "EX" else BLUE, label_pos="bottom")
        d.box(k, x, 31, w, 13, t, s, accent=AQUA if k == "EX" else BLUE, fs=9)
        if i < 4:
            d.box("pr" + k, x + w + 1.5, 29, 4, 17, "", None, accent="#757575")
            d.text(x + w + 3.5, 37.5, ["IF/ID", "ID/EX", "EX/MEM", "MEM/WB"][i], ha="center", va="center",
                   fontsize=7, rotation=90)
    for a, b in (("IF", "prIF"), ("prIF", "ID"), ("ID", "prID"), ("prID", "EX"), ("EX", "prEX"),
                 ("prEX", "MEM"), ("MEM", "prMEM"), ("prMEM", "WB")):
        d.arrow(a, b)
    d.box("haz", 22, 3, 28, 10, "hazard unit", "load-use stall, flush, precise halt", accent=ORANGE)
    d.box("fwd", 62, 3, 28, 10, "forwarding unit", "EX/MEM > MEM/WB > regfile", accent=ORANGE)
    d.arrow("EX", "haz", "redirect / trap", sa="b", sb="t", fa=0.25, fb=0.85, color=ORANGE, lpos=0.62, loff=(6, 0))
    d.arrow("haz", "IF", "stall", sa="l", sb="b", fb=0.5, color=ORANGE, rad=-0.3, lpos=0.5, loff=(-3, 0))
    d.arrow("haz", "ID", "flush / bubble", sa="t", sb="b", fa=0.25, fb=0.4, color=ORANGE, lpos=0.5, loff=(-6, 0))
    d.arrow("fwd", "EX", "fwd select", sa="t", sb="b", fa=0.3, fb=0.75, color=ORANGE, lpos=0.4, loff=(5, 0))
    d.arrow("MEM", "EX", "EX/MEM -> EX", sa="t", sb="t", fa=0.3, fb=0.7, color=BLUE, rad=0.5, lpos=0.5, loff=(0, 4.2))
    d.arrow("WB", "EX", "MEM/WB -> EX", sa="t", sb="t", fa=0.4, fb=0.35, color=BLUE, rad=0.32, lpos=0.5, loff=(0, 8.6))
    d.arrow("WB", "ID", None, sa="b", sb="b", fa=0.8, fb=0.85, color=AQUA, rad=-0.12)
    d.text(112, 21.5, "WB -> ID: regfile write-through", fontsize=7.5, ha="center")
    d.text(2, 0.5, "Static not-taken prediction, branches/jumps resolved in EX (2-cycle penalty). Exceptions halt "
                   "precisely (no Zicsr / trap vectors).", fontsize=8)
    d.save(os.path.join(FIG, "p2_architecture.png"))


def fig_pipeline_chart():
    os.makedirs(os.path.join(ROOT, "sim/fig"), exist_ok=True)
    subprocess.run(["vvp", "-n", "sim/tb_rv32i.vvp", "+HEX=programs/build/directed/hazard_load_use.hex",
                    "+TRACE=sim/fig/hlu.trace", "+PIPE=sim/fig/hlu.pipe"], cwd=ROOT, check=True,
                   stdout=subprocess.DEVNULL)
    rows = [ln.split() for ln in open(os.path.join(ROOT, "sim/fig/hlu.pipe"))][1:]
    cyc = {int(r[0]): r for r in rows}
    stall_c = next(c for c, r in sorted(cyc.items()) if r[10] == "1" and int(r[3], 16) == 0x154)   # stall_d column
    c0, c1 = stall_c - 3, stall_c + 7
    dis = {}
    for ln in open(os.path.join(ROOT, "programs/build/directed/hazard_load_use.dump")):
        m = re.match(r"\s+([0-9a-f]+):\s+[0-9a-f]{8}\s+(.*)", ln)
        if m:
            dis[int(m.group(1), 16)] = re.sub(r"\s+", " ", m.group(2).split("<")[0]).strip()
    occ = {}
    for c in range(c0, c1 + 1):
        r = cyc[c]
        ent = [("IF", int(r[1], 16), True), ("ID", int(r[3], 16), r[2] == "1"), ("EX", int(r[5], 16), r[4] == "1"),
               ("MEM", int(r[7], 16), r[6] == "1"), ("WB", int(r[9], 16), r[8] == "1")]
        for st, pc, v in ent:
            if v:
                occ.setdefault(pc, {})[c] = st
    pcs = sorted(p for p in occ if 0x14c <= p <= 0x168)
    fig, ax = plt.subplots(figsize=(11, 4.4))
    for i, pc in enumerate(pcs):
        y = len(pcs) - 1 - i
        cells = occ[pc]
        reached_ex = any(s in ("EX", "MEM", "WB") for s in cells.values())
        last = max(cells)
        for c, st in cells.items():
            prev = cells.get(c - 1)
            stall = prev == st and st in ("IF", "ID")
            flushed = (not reached_ex) and c == last
            fc = TINT[ORANGE] if stall else ("#eeeeee" if flushed else TINT[BLUE])
            ec = ORANGE if stall else ("#9e9e9e" if flushed else BLUE)
            ax.add_patch(Rectangle((c - 0.45, y - 0.38), 0.9, 0.76, fc=fc, ec=ec, lw=1,
                                   hatch="///" if flushed else None))
            ax.text(c, y, st + ("\nstall" if stall else ""), ha="center", va="center", fontsize=8, color=TEXT)
        if not reached_ex:
            ax.text(last + 0.55, y, "flushed (wrong path)", va="center", fontsize=8, color=TEXT2)
    fig.text(0.01, -0.02, f"cycle {stall_c}: lw is in EX and jalr (in ID) needs x5 -> IF/ID hold, a bubble enters EX.   "
                          f"cycle {stall_c + 2}: jalr resolves in EX -> PC redirect, 0x158 / 0x15c squashed.",
             fontsize=8.5, color=TEXT2)
    ax.set_yticks(range(len(pcs)))
    ax.set_yticklabels([f"0x{p:03x}  {dis.get(p, '')}" for p in reversed(pcs)], fontsize=8.5, family="monospace")
    ax.set_xticks(range(c0, c1 + 1))
    ax.set_xlim(c0 - 0.7, c1 + 2.8)
    ax.set_ylim(-0.7, len(pcs) - 0.3)
    ax.set_xlabel("clock cycle (from RTL simulation, tb_rv32i +PIPE trace)")
    ax.tick_params(axis="y", length=0)
    ax.spines["left"].set_visible(False)
    ax.grid(axis="x", color=GRID, lw=0.5)
    ax.set_axisbelow(True)
    ax.set_title("Load-use interlock then JALR flush: lw x5 -> jalr x1,0(x5) (directed test hazard_load_use)", loc="left",
                 fontsize=10.5)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "p2_pipeline_chart.png"), bbox_inches="tight")
    plt.close(fig)


def fig_cpi():
    data = []
    for f in sorted(glob.glob(os.path.join(ROOT, "sim/rv32ui/*.tb.log"))):
        if os.path.basename(f).startswith("reset_"):
            continue                                    # mid-run reset variant, not a plain run
        m = re.search(r"cycles=(\d+) instret=(\d+) CPI=([0-9.]+)", open(f).read())
        if m:
            data.append((os.path.basename(f).split(".")[0], float(m.group(3)), int(m.group(2))))
    data.sort(key=lambda t: t[1])
    fig, ax = plt.subplots(figsize=(11, 3.6))
    ax.bar(range(len(data)), [d[1] for d in data], color=BLUE, width=0.7)
    mean = sum(d[1] * d[2] for d in data) / sum(d[2] for d in data)
    ax.axhline(1.0, color=TEXT2, lw=0.8, ls=":")
    ax.axhline(mean, color=ORANGE, lw=1.2)
    ax.text(len(data) - 0.3, mean, f"weighted mean\nCPI {mean:.2f}", va="center", fontsize=8.5, color=TEXT)
    ax.text(len(data) - 0.3, 0.97, "ideal 1.0", va="top", fontsize=8, color=TEXT2)
    ax.set_xlim(-0.8, len(data) + 2.6)
    ax.set_xticks(range(len(data)))
    ax.set_xticklabels([d[0] for d in data], rotation=70, fontsize=7.5)
    ax.set_ylabel("cycles per instruction")
    ax.set_ylim(0, max(d[1] for d in data) * 1.15)
    ax.grid(axis="y", color=GRID, lw=0.6)
    ax.set_axisbelow(True)
    ax.set_title(f"CPI of the {len(data)} official riscv-tests (rv32ui) on the RTL pipeline -- all PASS, ISS-matched",
                 loc="left", fontsize=10.5)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "p2_cpi_rv32ui.png"), bbox_inches="tight")
    plt.close(fig)


def fig_coverage():
    rep = open(os.path.join(ROOT, "results/coverage_report.txt")).read()
    ev = re.findall(r"HIT\s+((?:haz|ctl|mem|arch)_\S+)\s+(\d+)", rep)
    names = [e[0] for e in ev][::-1]
    vals = [int(e[1]) for e in ev][::-1]
    fig, ax = plt.subplots(figsize=(8.5, 4.2))
    ax.barh(names, vals, color=BLUE, height=0.6)
    ax.set_xscale("log")
    for i, v in enumerate(vals):
        ax.text(v * 1.08, i, f"{v:,}", va="center", fontsize=8, color=TEXT)
    ax.set_xlim(1, max(vals) * 6)
    ax.set_xlabel("event count, merged over all regression runs (log scale)")
    ax.grid(axis="x", color=GRID, lw=0.6)
    ax.set_axisbelow(True)
    tot = re.search(r"bins covered: (.*)", rep).group(1)
    ax.set_title(f"Hazard / control / memory coverage events -- bins covered {tot}", loc="left", fontsize=10.5)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "p2_hazard_coverage.png"), bbox_inches="tight")
    plt.close(fig)


def fig_utilization():
    txt = open(os.path.join(ROOT, "results/yosys/utilization_xc7_arty_rv32i_top.txt")).read()

    def cnt(p):
        return sum(int(m) for m in re.findall(p + r"\s+(\d+)", txt))
    used = {"LUT": cnt(r"LUT[1-6]") + 4 * cnt(r"RAM32M") + 2 * cnt(r"RAM64M"), "FF": cnt(r"FD[CPRS]E"),
            "BRAM36": cnt(r"RAMB36E1") + 0.5 * cnt(r"RAMB18E1"), "DSP48": cnt(r"DSP48E1")}
    cap = {"LUT": 20800, "FF": 41600, "BRAM36": 50, "DSP48": 90}
    pct = [100.0 * used[n] / cap[n] for n in cap]
    fig, ax = plt.subplots(figsize=(7.5, 2.8))
    ax.barh(list(cap), pct, color=BLUE, height=0.5)
    for i, n in enumerate(cap):
        ax.text(pct[i] + 0.3, i, f"{used[n]:g} / {cap[n]}  ({pct[i]:.1f} %)", va="center", fontsize=8.5, color=TEXT)
    ax.set_xlim(0, max(pct) * 1.6 + 2)
    ax.invert_yaxis()
    ax.set_xlabel("% of XC7A35T (Arty A7-35T)")
    ax.grid(axis="x", color=GRID, lw=0.6)
    ax.set_axisbelow(True)
    ax.set_title("arty_rv32i_top resource estimate -- Yosys synth_xilinx (not Vivado)", loc="left", fontsize=10.5)
    fig.tight_layout()
    fig.savefig(os.path.join(FIG, "p2_utilization.png"), bbox_inches="tight")
    plt.close(fig)


def main():
    os.makedirs(FIG, exist_ok=True)
    fig_architecture(); fig_pipeline_chart(); fig_cpi(); fig_coverage(); fig_utilization()
    print("figures:", ", ".join(sorted(os.listdir(FIG))))


if __name__ == "__main__":
    main()
