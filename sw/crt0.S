// C runtime start-up: set stack, clear .bss, call main, report result to TOHOST.
  .section .text.init
  .globl _start
_start:
  la sp, __stack_top
  la t0, __bss_start
  la t1, _end
1:
  bgeu t0, t1, 2f
  sw zero, 0(t0)
  addi t0, t0, 4
  j 1b
2:
  call main
  // main returns 0 on success, n>0 for failure n
  li t0, 0x10000
  beqz a0, 3f
  slli a0, a0, 1
  ori a0, a0, 1
  sw a0, 0(t0)
  j .
3:
  li a0, 1
  sw a0, 0(t0)
  j .
