// Directed tests for the custom AI extension, including pipeline interactions:
// AI.MAC reads rd as a third source, so it needs forwarding/stalls on rd too.
#include "asm_check.h"
RVTEST_RV32U
RVTEST_CODE_BEGIN
  // ---- AI.MAC basic: rd = rd + rs1*rs2 ----
  li a0, 100; li a1, 7; li a2, -3
  AI_MAC(a0, a1, a2)                 // 100 + (7 * -3) = 79
  CHECK(1, a0, 79)
  // ---- MAC chain: accumulator forwarded from the previous MAC (EX/MEM -> EX on rd) ----
  li s0, 0; li a1, 3; li a2, 5
  AI_MAC(s0, a1, a2)                 // 15
  AI_MAC(s0, a1, a2)                 // 30
  AI_MAC(s0, a1, a2)                 // 45
  CHECK(2, s0, 45)
  // ---- MAC accumulator from two instructions back (MEM/WB -> EX on rd) ----
  li s1, 1000
  nop
  AI_MAC(s1, a1, a2)                 // 1015
  CHECK(3, s1, 1015)
  // ---- MAC accumulator produced by a load (load-use stall on rd) ----
  la t0, acc_word
  lw s2, 0(t0)                       // 0x12345
  AI_MAC(s2, a1, a2)                 // +15
  CHECK(4, s2, 0x12354)
  // ---- MAC multiplicand produced by a load (load-use stall on rs1) ----
  lw a3, 4(t0)                       // -2
  li s3, 10
  AI_MAC(s3, a3, a2)                 // 10 + (-2*5) = 0
  CHECK(5, s3, 0)
  // ---- MAC wraps modulo 2^32 (low 32 bits of the product) ----
  li s4, 1; li a4, 0x10000; li a5, 0x10001
  AI_MAC(s4, a4, a5)                 // 1 + 0x1_0001_0000 -> 0x0001_0001
  CHECK(6, s4, 0x00010001)
  // ---- MAC with rd == rs1 ----
  li a6, 6
  AI_MAC(a6, a6, a6)                 // 6 + 36 = 42
  CHECK(7, a6, 42)

  // ---- AI.VDOT4: signed INT8 lanes ----
  li a0, 0x04030201; li a1, 0x08070605
  AI_VDOT4(a2, a0, a1)               // 5+12+21+32 = 70
  CHECK(10, a2, 70)
  li a0, 0x80FF7F01; li a1, 0x80FF7F01   // lanes [1,127,-1,-128]^2
  AI_VDOT4(a2, a0, a1)               // 1 + 16129 + 1 + 16384 = 32515
  CHECK(11, a2, 32515)
  li a0, 0x0000FF80; li a1, 0x00007F7F   // [-128,-1,0,0].[127,127,0,0]
  AI_VDOT4(a2, a0, a1)               // -16256 - 127 = -16383
  CHECK(12, a2, -16383)
  // VDOT4 result forwarded straight into another VDOT4 operand
  li a0, 0x01010101; li a1, 0x02020202
  AI_VDOT4(a3, a0, a1)               // 8
  AI_VDOT4(a4, a3, a0)               // lanes of a3 = [8,0,0,0] . [1,1,1,1] = 8
  CHECK(13, a4, 8)

  // ---- AI.RELU ----
  li a0, -5;          AI_RELU(a1, a0); CHECK(20, a1, 0)
  li a0, 5;           AI_RELU(a1, a0); CHECK(21, a1, 5)
  li a0, 0x80000000;  AI_RELU(a1, a0); CHECK(22, a1, 0)
  li a0, 0x7fffffff;  AI_RELU(a1, a0); CHECK(23, a1, 0x7fffffff)
  li a0, 0;           AI_RELU(a1, a0); CHECK(24, a1, 0)

  // ---- AI.SMAX / AI.SMIN are signed ----
  li a0, -1; li a1, 1
  AI_SMAX(a2, a0, a1); CHECK(30, a2, 1)
  AI_SMIN(a2, a0, a1); CHECK(31, a2, -1)
  li a0, 0x80000000; li a1, 0x7fffffff
  AI_SMAX(a2, a0, a1); CHECK(32, a2, 0x7fffffff)
  AI_SMIN(a2, a0, a1); CHECK(33, a2, 0x80000000)

  // ---- AI.CLIP8 boundaries ----
  li a0, 127;   AI_CLIP8(a1, a0); CHECK(40, a1, 127)
  li a0, 128;   AI_CLIP8(a1, a0); CHECK(41, a1, 127)
  li a0, -128;  AI_CLIP8(a1, a0); CHECK(42, a1, -128)
  li a0, -129;  AI_CLIP8(a1, a0); CHECK(43, a1, -128)
  li a0, 0x7fffffff; AI_CLIP8(a1, a0); CHECK(44, a1, 127)
  li a0, 0x80000000; AI_CLIP8(a1, a0); CHECK(45, a1, -128)

  // ---- writes to x0 are discarded ----
  li a0, 3
  AI_MAC(x0, a0, a0)
  CHECK(50, x0, 0)

  RVTEST_PASS
fail:
  RVTEST_FAIL
RVTEST_CODE_END
  .data
RVTEST_DATA_BEGIN
acc_word: .word 0x12345
          .word -2
RVTEST_DATA_END
