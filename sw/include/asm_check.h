// Self-checking helpers for directed assembly tests.
#include "riscv_test.h"
#define AI_MAC(rd, rs1, rs2)   .insn r 0x0b, 0, 0, rd, rs1, rs2
#define AI_VDOT4(rd, rs1, rs2) .insn r 0x0b, 1, 0, rd, rs1, rs2
#define AI_RELU(rd, rs1)       .insn r 0x0b, 2, 0, rd, rs1, x0
#define AI_SMAX(rd, rs1, rs2)  .insn r 0x0b, 3, 0, rd, rs1, rs2
#define AI_SMIN(rd, rs1, rs2)  .insn r 0x0b, 4, 0, rd, rs1, rs2
#define AI_CLIP8(rd, rs1)      .insn r 0x0b, 5, 0, rd, rs1, x0
// CHECK: fail with test number n unless reg == val (uses t6)
#define CHECK(n, reg, val) li gp, n; li t6, val; bne reg, t6, fail
