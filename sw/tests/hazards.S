// Directed pipeline-hazard tests: forwarding at each distance, load-use stalls on every
// source, store-data forwarding, control flow that depends on just-computed values,
// and predictor training (loop branch becomes predictable).
#include "asm_check.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  // ---- ALU->ALU forwarding at distance 1, 2, 3 on rs1 and rs2 ----
  li a0, 1
  addi a1, a0, 1          // dist 1 on rs1 -> 2
  add  a2, a0, a1         // dist 1 rs2 (a1), dist 2 rs1 (a0) -> 3
  nop
  add  a3, a1, a2         // dist 2 rs1? (a1 dist 3, a2 dist 2) -> 5
  CHECK(1, a1, 2)
  CHECK(2, a2, 3)
  CHECK(3, a3, 5)
  // ---- newest producer wins when two in-flight instructions write the same reg ----
  li a0, 10
  li a0, 20
  addi a1, a0, 0
  CHECK(4, a1, 20)
  // ---- no forwarding from x0 ----
  addi x0, x0, 5
  add a1, x0, x0
  CHECK(5, a1, 0)
  // ---- load-use on rs1, rs2, and load -> store data ----
  la t0, data
  lw a0, 0(t0)            // 0x11
  addi a1, a0, 1          // stall on rs1
  CHECK(6, a1, 0x12)
  lw a0, 4(t0)            // 0x22
  add a1, x0, a0          // stall on rs2
  CHECK(7, a1, 0x22)
  lw a0, 0(t0)
  sw a0, 8(t0)            // stall, store data from load
  lw a1, 8(t0)
  CHECK(8, a1, 0x11)
  // ---- load -> load address ----
  la t1, ptr
  lw a0, 0(t1)            // address of data
  lw a1, 4(a0)            // 0x22
  CHECK(9, a1, 0x22)
  // ---- ALU -> store address and store data, byte/half stores then reload ----
  li a0, 0xA5
  addi a2, t0, 12
  sb a0, 1(a2)            // forward both address and data
  lw a1, 12(t0)
  CHECK(10, a1, 0x0000A500)
  li a0, -2
  sh a0, 14(t0)
  lh a1, 14(t0)
  CHECK(11, a1, -2)
  lhu a1, 14(t0)
  CHECK(12, a1, 0xFFFE)
  // ---- branch on a value produced by the previous instruction / by a load ----
  li a0, 5
  addi a0, a0, -5
  bnez a0, fail_13
  j 1f
fail_13: li gp, 13; j fail
1:
  lw a0, 0(t0)
  li a1, 0x11
  bne a0, a1, fail_14
  j 2f
fail_14: li gp, 14; j fail
2:
  // ---- JALR target produced by the previous instruction and by a load ----
  la a0, 3f
  jalr ra, 0(a0)
  li gp, 15; j fail
3:
  la t1, jt
  lw a0, 0(t1)
  jalr ra, 0(a0)
  li gp, 16; j fail
4:
  // ---- link register value is usable immediately ----
  jal ra, 5f
5:
  la a1, 5b
  li gp, 17
  bne ra, a1, fail
  // ---- loop: the backward branch should become predictable ----
  li a0, 0
  li a1, 50
6:
  addi a0, a0, 2
  addi a1, a1, -1
  bnez a1, 6b
  CHECK(18, a0, 100)
  // ---- function call / return inside a loop (JAL + JALR prediction) ----
  li s0, 0
  li s1, 10
7:
  jal ra, add3
  addi s1, s1, -1
  bnez s1, 7b
  CHECK(19, s0, 30)
  // ---- self-modifying code: the patched instruction directly follows FENCE.I, so it is
  //      already in the pipeline when the store commits; FENCE.I must force a refetch ----
  la t0, smc
  la t1, smc_new
  lw t2, 0(t1)            // encoding of "li a0, 42"
  li a0, 0
  sw t2, 0(t0)
  fence.i
smc:
  li a0, 7                // overwritten with "li a0, 42" before it executes
  CHECK(20, a0, 42)
  RVTEST_PASS
smc_new:
  li a0, 42
add3:
  addi s0, s0, 3
  ret
fail:
  RVTEST_FAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
data: .word 0x11, 0x22, 0, 0
ptr:  .word data
jt:   .word 4b
RVTEST_DATA_END
