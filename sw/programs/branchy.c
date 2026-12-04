// Control-flow-heavy kernels used to measure the branch predictor:
// insertion sort, CRC-32 (bitwise), and a small recursive Fibonacci.
#include <stdint.h>
#include "soc.h"

#define NS 200
static int32_t a[NS];

static void isort(int32_t *v, int n) {
  for (int i = 1; i < n; i++) {
    int32_t k = v[i]; int j = i - 1;
    while (j >= 0 && v[j] > k) { v[j + 1] = v[j]; j--; }
    v[j + 1] = k;
  }
}

__attribute__((noinline)) static uint32_t crc32(const uint8_t *p, int n) {
  uint32_t c = 0xFFFFFFFFu;
  for (int i = 0; i < n; i++) {
    c ^= p[i];
    for (int k = 0; k < 8; k++) c = (c & 1) ? (c >> 1) ^ 0xEDB88320u : c >> 1;
  }
  return ~c;
}

__attribute__((noinline)) static int fib(int n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }

int main(void) {
  uint32_t s = 12345;
  for (int i = 0; i < NS; i++) { s = s * 1103515245u + 12345u; a[i] = (int32_t)(s >> 8) % 1000; }
  uint32_t t0 = rdcycle();
  isort(a, NS);
  uint32_t t1 = rdcycle();
  for (int i = 1; i < NS; i++) if (a[i - 1] > a[i]) return 1;
  static volatile const char *volatile msgp;
  static const char msg[] = "The quick brown fox jumps over the lazy dog";
  msgp = msg;
  uint32_t t2 = rdcycle();
  uint32_t c = crc32((const uint8_t *)msgp, sizeof msg - 1);
  uint32_t t3 = rdcycle();
  if (c != 0x414FA339u) return 2;
  uint32_t t4 = rdcycle();
  int f = fib(15);
  uint32_t t5 = rdcycle();
  if (f != 610) return 3;
  putstr("isort200 cycles="); putdec(t1 - t0); putstr("\n");
  putstr("crc32 cycles="); putdec(t3 - t2); putstr("\n");
  putstr("fib15 cycles="); putdec(t5 - t4); putstr("\n");
  return 0;
}
