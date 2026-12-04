// Bare-metal support for the soc_top test system.
#pragma once
#include <stdint.h>

#define SOC_CYCLE   (*(volatile uint32_t *)0x10004u)
#define SOC_PUTCHAR (*(volatile uint32_t *)0x10008u)

static inline uint32_t rdcycle(void) { return SOC_CYCLE; }

static inline void putstr(const char *s) { while (*s) SOC_PUTCHAR = (uint8_t)*s++; }

static inline void putdec(uint32_t v) {
  char b[12]; int n = 0;
  do { b[n++] = (char)('0' + v % 10); v /= 10; } while (v);
  while (n) SOC_PUTCHAR = (uint8_t)b[--n];
}

// Custom AI extension (custom-0 opcode), see docs/isa_extension.md
static inline int32_t ai_mac(int32_t acc, int32_t a, int32_t b) {
  __asm__ volatile(".insn r 0x0b, 0, 0, %0, %1, %2" : "+r"(acc) : "r"(a), "r"(b));
  return acc;
}
static inline int32_t ai_vdot4(uint32_t a, uint32_t b) {
  int32_t r; __asm__ (".insn r 0x0b, 1, 0, %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline int32_t ai_relu(int32_t a) {
  int32_t r; __asm__ (".insn r 0x0b, 2, 0, %0, %1, x0" : "=r"(r) : "r"(a)); return r;
}
static inline int32_t ai_clip8(int32_t a) {
  int32_t r; __asm__ (".insn r 0x0b, 5, 0, %0, %1, x0" : "=r"(r) : "r"(a)); return r;
}
