// INT8 fully-connected layer (y = clip8(relu(W x + b) >> shift)) on a 64x64 weight matrix,
// computed three ways and checked against each other:
//   1. plain C (RV32IM, compiled by clang -O2)
//   2. AI.MAC   (one multiply-accumulate per element)
//   3. AI.VDOT4 (four INT8 products per instruction) + AI.RELU + AI.CLIP8
// Cycle counts come from the SoC cycle counter and are printed for the README table.
#include <stdint.h>
#include "soc.h"

#define N 64
#define SHIFT 7

static int8_t  W[N][N] __attribute__((aligned(4)));
static int8_t  X[N]    __attribute__((aligned(4)));
static int32_t B[N];
static int8_t  Y0[N], Y1[N], Y2[N];

static uint32_t lfsr = 0xACE1u;
static int8_t rnd8(void) {
  lfsr = lfsr * 1664525u + 1013904223u;
  return (int8_t)(lfsr >> 24);
}

static void fc_scalar(int8_t *y) {
  for (int i = 0; i < N; i++) {
    int32_t acc = B[i];
    for (int j = 0; j < N; j++) acc += (int32_t)W[i][j] * (int32_t)X[j];
    if (acc < 0) acc = 0;
    acc >>= SHIFT;
    if (acc > 127) acc = 127;
    y[i] = (int8_t)acc;
  }
}

static void fc_mac(int8_t *y) {
  for (int i = 0; i < N; i++) {
    int32_t acc = B[i];
    for (int j = 0; j < N; j++) acc = ai_mac(acc, W[i][j], X[j]);
    y[i] = (int8_t)ai_clip8(ai_relu(acc) >> SHIFT);
  }
}

static void fc_vdot4(int8_t *y) {
  const uint32_t *x4 = (const uint32_t *)X;
  for (int i = 0; i < N; i++) {
    const uint32_t *w4 = (const uint32_t *)W[i];
    int32_t acc = B[i];
    for (int j = 0; j < N / 4; j++) acc += ai_vdot4(w4[j], x4[j]);
    y[i] = (int8_t)ai_clip8(ai_relu(acc) >> SHIFT);
  }
}

static void report(const char *name, uint32_t cyc) {
  putstr(name); putstr(" cycles="); putdec(cyc); putstr("\n");
}

int main(void) {
  for (int i = 0; i < N; i++) {
    for (int j = 0; j < N; j++) W[i][j] = rnd8();
    X[i] = rnd8();
    B[i] = (int32_t)(int16_t)(rnd8() * 37);
  }
  uint32_t t0 = rdcycle(); fc_scalar(Y0);
  uint32_t t1 = rdcycle(); fc_mac(Y1);
  uint32_t t2 = rdcycle(); fc_vdot4(Y2);
  uint32_t t3 = rdcycle();
  report("fc64_scalar", t1 - t0);
  report("fc64_ai_mac", t2 - t1);
  report("fc64_ai_vdot4", t3 - t2);

  int nonzero = 0;
  for (int i = 0; i < N; i++) {
    if (Y0[i] != Y1[i]) return 1;
    if (Y0[i] != Y2[i]) return 2;
    nonzero += Y0[i] != 0;
  }
  if (nonzero == 0) return 3;   // guard against a degenerate test
  return 0;
}
