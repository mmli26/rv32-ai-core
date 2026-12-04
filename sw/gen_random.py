#!/usr/bin/env python3
"""Random instruction-stream generator for lockstep testing.

Produces an assembly program with dense register dependencies (small register pool),
loads/stores of every width, all RV32IM ops, all AI-extension ops, forward branches,
counted loops, and calls. There are no expected values in the program: correctness is
established by the testbench comparing every retired instruction with the ISS.
"""
import argparse
import random

POOL = ["x%d" % i for i in (5, 6, 7, 8, 9, 10, 11, 12)]   # small pool => many hazards
BASE = "x31"      # pointer to scratch buffer (never written by random code)
LOOPC = "x30"     # loop counter (never written by random code)
SPECIAL = [0, 1, -1, 0x7FFFFFFF, -0x80000000, 127, -128, 128, -129, 0x80FF7F01]

R_OPS = ["add", "sub", "and", "or", "xor", "sll", "srl", "sra", "slt", "sltu",
         "mul", "mulh", "mulhsu", "mulhu", "div", "divu", "rem", "remu"]
I_OPS = ["addi", "andi", "ori", "xori", "slti", "sltiu"]
SH_OPS = ["slli", "srli", "srai"]
AI_OPS = {"mac": 0, "vdot4": 1, "relu": 2, "smax": 3, "smin": 4, "clip8": 5}
LOADS = [("lb", 1), ("lbu", 1), ("lh", 2), ("lhu", 2), ("lw", 4)]
STORES = [("sb", 1), ("sh", 2), ("sw", 4)]
BRANCHES = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]


class Gen:
    def __init__(self, rng):
        self.r = rng
        self.lbl = 0
        self.out = []

    def label(self):
        self.lbl += 1
        return "L%d" % self.lbl

    def reg(self, allow_x0=False):
        if allow_x0 and self.r.random() < 0.05:
            return "x0"
        return self.r.choice(POOL)

    def simple(self):
        """One non-control-flow instruction (may be several asm lines for li)."""
        r, k = self.r, self.r.random()
        if k < 0.30:
            return ["%s %s, %s, %s" % (r.choice(R_OPS), self.reg(True), self.reg(True), self.reg(True))]
        if k < 0.42:
            return ["%s %s, %s, %d" % (r.choice(I_OPS), self.reg(True), self.reg(True), r.randint(-2048, 2047))]
        if k < 0.47:
            return ["%s %s, %s, %d" % (r.choice(SH_OPS), self.reg(True), self.reg(True), r.randint(0, 31))]
        if k < 0.50:
            return ["lui %s, %d" % (self.reg(True), r.randint(0, 0xFFFFF))]
        if k < 0.52:
            return ["auipc %s, %d" % (self.reg(True), r.randint(0, 0xFFFFF))]
        if k < 0.55:
            return ["li %s, %d" % (self.reg(), r.choice(SPECIAL))]
        if k < 0.72:
            op = r.choice(list(AI_OPS))
            return [".insn r 0x0b, %d, 0, %s, %s, %s" % (AI_OPS[op], self.reg(True), self.reg(), self.reg())]
        if k < 0.86:
            op, w = r.choice(LOADS)
            return ["%s %s, %d(%s)" % (op, self.reg(True), r.randrange(0, 256, w), BASE)]
        op, w = r.choice(STORES)
        return ["%s %s, %d(%s)" % (op, self.reg(), r.randrange(0, 256, w), BASE)]

    def block(self, n, allow_ctrl=True):
        lines = []
        while n > 0:
            k = self.r.random()
            if allow_ctrl and k < 0.08:
                # forward branch over 1..3 instructions
                end = self.label()
                lines.append("%s %s, %s, %s" % (self.r.choice(BRANCHES), self.reg(True), self.reg(True), end))
                for _ in range(self.r.randint(1, 3)):
                    lines += self.simple()
                lines.append(end + ":")
                n -= 3
            elif allow_ctrl and k < 0.11:
                # counted loop with a random body
                top = self.label()
                lines.append("li %s, %d" % (LOOPC, self.r.randint(2, 12)))
                lines.append(top + ":")
                lines += self.block(self.r.randint(2, 6), allow_ctrl=False)
                lines.append("addi %s, %s, -1" % (LOOPC, LOOPC))
                lines.append("bnez %s, %s" % (LOOPC, top))
                n -= 6
            elif allow_ctrl and k < 0.13:
                lines.append("jal ra, sub%d" % self.r.randint(0, 3))
                n -= 1
            elif allow_ctrl and k < 0.14:
                end = self.label()
                lines.append("jal x0, " + end)
                lines += self.simple()
                lines.append(end + ":")
                n -= 2
            else:
                lines += self.simple()
                n -= 1
        return lines


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--length", type=int, default=600)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    g = Gen(rng)
    print("// random lockstep test, seed=%d" % a.seed)
    print('#include "riscv_test.h"')
    print("RVTEST_RV32U\nRVTEST_CODE_BEGIN")
    print("  la %s, buf" % BASE)
    for rg in POOL:
        print("  li %s, %d" % (rg, rng.choice(SPECIAL) if rng.random() < 0.3 else rng.randint(-2**31, 2**31 - 1)))
    for line in g.block(a.length):
        print(line if line.endswith(":") else "  " + line)
    print("  RVTEST_PASS")
    # leaf subroutines (do not touch ra, BASE, LOOPC)
    for i in range(4):
        print("sub%d:" % i)
        for line in g.block(rng.randint(2, 5), allow_ctrl=False):
            print("  " + line)
        print("  ret")
    print("RVTEST_CODE_END\n  .data\nRVTEST_DATA_BEGIN\n  .align 4\nbuf:")
    for _ in range(64):
        print("  .word 0x%08x" % rng.getrandbits(32))
    print("RVTEST_DATA_END")


if __name__ == "__main__":
    main()
