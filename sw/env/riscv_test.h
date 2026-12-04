// Minimal riscv-tests environment for this core: no CSRs, no traps.
// Results are reported through the TOHOST MMIO register at 0x10000.
#ifndef RISCV_TEST_H
#define RISCV_TEST_H

#define TOHOST_ADDR 0x10000

#define RVTEST_RV32U .macro init; .endm
#define RVTEST_RV64U RVTEST_RV32U
#define TESTNUM gp

#define RVTEST_CODE_BEGIN                \
  .section .text.init;                   \
  .align 6;                              \
  .globl _start;                         \
_start:                                  \
  li TESTNUM, 0;                         \
  init;

#define RVTEST_CODE_END

#define RVTEST_PASS                      \
  fence;                                 \
  li TESTNUM, 1;                         \
  li t0, TOHOST_ADDR;                    \
  sw TESTNUM, 0(t0);                     \
1: j 1b;

#define RVTEST_FAIL                      \
  fence;                                 \
1: beqz TESTNUM, 1b;                     \
  sll TESTNUM, TESTNUM, 1;               \
  or TESTNUM, TESTNUM, 1;                \
  li t0, TOHOST_ADDR;                    \
  sw TESTNUM, 0(t0);                     \
1: j 1b;

#define EXTRA_DATA
#define RVTEST_DATA_BEGIN EXTRA_DATA .align 4; .global begin_signature; begin_signature:
#define RVTEST_DATA_END .align 4; .global end_signature; end_signature:

#endif
