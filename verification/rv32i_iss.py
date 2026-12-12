#!/usr/bin/env python3
"""
rv32i_iss.py -- Reference instruction-set simulator for the rv32i_pipeline SoC.

An independent, architectural (non-pipelined) model of RV32I used as the golden
reference. It mirrors the SoC's architectural contract:
  * modified Harvard: fetch from the initial image (IMEM), loads/stores to a
    writable copy (DMEM); both initialized from the same flat binary at 0x0
  * exceptions HALT (no CSRs): ECALL, EBREAK, illegal instruction, misaligned
    fetch target, misaligned load/store
Produces a retirement trace in exactly the format written by tb_rv32i.sv:

  pc insn pc_next trap rd rd_wdata mem_addr rmask wmask wdata
  (hex fields; trap entries carry zeros after the trap flag)

Usage:
  rv32i_iss.py prog.bin --trace out.trace [--regs out.regs] [--dmem out.dmem]
               [--max-steps N] [--mem-words 4096]
Exit status 0 always; the final status line reports cause/gp.
"""
import argparse
import sys

MASK = 0xFFFFFFFF
CAUSE = {"none": 0, "ecall": 1, "ebreak": 2, "illegal": 3,
         "misalign_fetch": 4, "misalign_load": 5, "misalign_store": 6}


def sx(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


class RV32ISS:
    def __init__(self, image: bytes, mem_words=4096):
        self.nbytes = mem_words * 4
        img = image + b"\x00" * (self.nbytes - len(image))
        self.imem = bytes(img)            # fetch side: never written
        self.dmem = bytearray(img)        # load/store side
        self.x = [0] * 32
        self.pc = 0
        self.halted = False
        self.cause = 0
        self.trace = []
        self.steps = 0

    # --------------------------------------------------------------- memory
    def _a(self, addr):
        return addr % self.nbytes         # RTL word index wraps modulo memory size

    def fetch(self, pc):
        a = self._a(pc & ~3)
        return int.from_bytes(self.imem[a:a + 4], "little")

    def load_word(self, addr):
        a = self._a(addr & ~3)
        return int.from_bytes(self.dmem[a:a + 4], "little")

    def store(self, addr, value, nbytes):
        a = self._a(addr)
        for i in range(nbytes):
            self.dmem[(a + i) % self.nbytes] = (value >> (8 * i)) & 0xFF

    # ----------------------------------------------------------------- step
    def step(self):
        pc, insn = self.pc, self.fetch(self.pc)
        op, rd, f3 = insn & 0x7F, (insn >> 7) & 0x1F, (insn >> 12) & 7
        rs1, rs2, f7 = (insn >> 15) & 0x1F, (insn >> 20) & 0x1F, insn >> 25
        a, b = self.x[rs1], self.x[rs2]
        imm_i = sx(insn >> 20, 12)
        imm_s = sx(((insn >> 25) << 5) | ((insn >> 7) & 0x1F), 12)
        imm_b = sx(((insn >> 31) << 12) | (((insn >> 7) & 1) << 11) |
                   (((insn >> 25) & 0x3F) << 5) | (((insn >> 8) & 0xF) << 1), 13)
        imm_u = insn & 0xFFFFF000
        imm_j = sx(((insn >> 31) << 20) | (((insn >> 12) & 0xFF) << 12) |
                   (((insn >> 20) & 1) << 11) | (((insn >> 21) & 0x3FF) << 1), 21)
        nxt = (pc + 4) & MASK
        wr, val = False, 0
        maddr, rmask, wmask, wdata = 0, 0, 0, 0
        trap = None

        def illegal():
            return "illegal"

        if insn & 3 != 3:
            trap = illegal()
        elif op == 0x37:                                  # LUI
            wr, val = True, imm_u
        elif op == 0x17:                                  # AUIPC
            wr, val = True, (pc + imm_u) & MASK
        elif op == 0x6F:                                  # JAL
            tgt = (pc + imm_j) & MASK
            if tgt & 2:
                trap = "misalign_fetch"
            else:
                wr, val, nxt = True, (pc + 4) & MASK, tgt
        elif op == 0x67:                                  # JALR
            if f3 != 0:
                trap = illegal()
            else:
                tgt = (a + imm_i) & MASK & ~1
                if tgt & 2:
                    trap = "misalign_fetch"
                else:
                    wr, val, nxt = True, (pc + 4) & MASK, tgt
        elif op == 0x63:                                  # BRANCH
            sa, sb = sx(a, 32), sx(b, 32)
            conds = {0: a == b, 1: a != b, 4: sa < sb, 5: sa >= sb, 6: a < b, 7: a >= b}
            if f3 not in conds:
                trap = illegal()
            elif conds[f3]:
                tgt = (pc + imm_b) & MASK
                if tgt & 2:
                    trap = "misalign_fetch"
                else:
                    nxt = tgt
        elif op == 0x03:                                  # LOAD
            addr = (a + imm_i) & MASK
            if f3 not in (0, 1, 2, 4, 5):
                trap = illegal()
            elif (f3 & 3) == 1 and addr & 1 or (f3 & 3) == 2 and addr & 3:
                trap = "misalign_load"
            else:
                w = self.load_word(addr)
                off = addr & 3
                if f3 == 0:
                    v = sx(w >> (8 * off), 8)
                elif f3 == 1:
                    v = sx(w >> (8 * (off & 2)), 16)
                elif f3 == 2:
                    v = w
                elif f3 == 4:
                    v = (w >> (8 * off)) & 0xFF
                else:
                    v = (w >> (8 * (off & 2))) & 0xFFFF
                wr, val = True, v & MASK
                maddr, rmask = addr, 0xF
        elif op == 0x23:                                  # STORE
            addr = (a + imm_s) & MASK
            if f3 > 2:
                trap = illegal()
            elif f3 == 1 and addr & 1 or f3 == 2 and addr & 3:
                trap = "misalign_store"
            else:
                n = 1 << f3
                off = addr & 3
                self.store(addr, b, n)
                wmask = ((1 << n) - 1) << off
                lane = 0
                for i in range(4):
                    if wmask >> i & 1:
                        lane |= 0xFF << (8 * i)
                maddr, wdata = addr, ((b << (8 * off)) & lane) & MASK
        elif op == 0x13:                                  # OP-IMM
            sh = (insn >> 20) & 0x1F
            if f3 == 1 and f7 != 0 or f3 == 5 and f7 not in (0, 0x20):
                trap = illegal()
            else:
                wr = True
                val = {0: a + imm_i, 2: int(sx(a, 32) < imm_i), 3: int(a < (imm_i & MASK)),
                       4: a ^ (imm_i & MASK), 6: a | (imm_i & MASK), 7: a & (imm_i & MASK),
                       1: a << sh,
                       5: (sx(a, 32) >> sh) if f7 == 0x20 else (a >> sh)}[f3] & MASK
        elif op == 0x33:                                  # OP
            if not (f7 == 0 or (f7 == 0x20 and f3 in (0, 5))):
                trap = illegal()
            else:
                sh = b & 0x1F
                wr = True
                val = {0: (a - b) if f7 == 0x20 else (a + b), 1: a << sh,
                       2: int(sx(a, 32) < sx(b, 32)), 3: int(a < b), 4: a ^ b,
                       5: (sx(a, 32) >> sh) if f7 == 0x20 else (a >> sh),
                       6: a | b, 7: a & b}[f3] & MASK
        elif op == 0x0F:                                  # FENCE (FENCE.I unsupported)
            if f3 != 0:
                trap = illegal()
        elif op == 0x73:                                  # SYSTEM
            trap = {0x00000073: "ecall", 0x00100073: "ebreak"}.get(insn, "illegal")
        else:
            trap = illegal()

        self.steps += 1
        if trap:
            self.halted, self.cause = True, CAUSE[trap]
            self.trace.append((pc, insn, 0, 1, 0, 0, 0, 0, 0, 0))
            return
        rd_eff = rd if (wr and rd != 0) else 0
        if rd_eff:
            self.x[rd] = val
        self.trace.append((pc, insn, nxt, 0, rd_eff, val if rd_eff else 0, maddr, rmask, wmask, wdata))
        self.pc = nxt

    def run(self, max_steps=2_000_000):
        while not self.halted and self.steps < max_steps:
            self.step()


def fmt(t):
    return "%08x %08x %08x %d %02d %08x %08x %x %x %08x" % t


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bin")
    ap.add_argument("--trace")
    ap.add_argument("--regs")
    ap.add_argument("--dmem")
    ap.add_argument("--max-steps", type=int, default=2_000_000)
    ap.add_argument("--mem-words", type=int, default=4096)
    a = ap.parse_args()
    iss = RV32ISS(open(a.bin, "rb").read(), a.mem_words)
    iss.run(a.max_steps)
    if a.trace:
        with open(a.trace, "w") as f:
            for t in iss.trace:
                f.write(fmt(t) + "\n")
    if a.regs:
        with open(a.regs, "w") as f:
            for i in range(1, 32):
                f.write("x%02d %08x\n" % (i, iss.x[i]))
    if a.dmem:
        with open(a.dmem, "w") as f:
            for i in range(0, iss.nbytes, 4):
                f.write("%08x\n" % int.from_bytes(iss.dmem[i:i + 4], "little"))
    print(f"ISS: steps={iss.steps} halted={iss.halted} cause={iss.cause} "
          f"pc=0x{iss.pc:08x} gp=0x{iss.x[3]:08x}")


if __name__ == "__main__":
    sys.exit(main())
