#include "ecdsa_hw.h"
#include "hw_if.h"
#include "testvectors_seeds.h"

#include <stdalign.h>
#include <string.h>

#define OP_MONT   0u
#define OP_ECADD  1u
#define OP_ECMUL  2u
#define OP_MODADD 3u
#define OP_MODSUB 4u

#define DMA_WORDS 32                     // one DMA word is 1024 bits = 32 uint32_t

// Shared with the FPGA. Each slot is 128-byte aligned, the arrays are static and zero
// initialized, and only the low BN_WORDS of a slot are ever written, so the padding above
// a value stays zero.
typedef struct {
  alignas(128) uint32_t in[10][DMA_WORDS];
  alignas(128) uint32_t out[4][DMA_WORDS];
} dma_area_t;

static dma_area_t dma;

static uint32_t last_cycles, total_cycles, error_seen;

static void load(int slot, const uint32_t *v) {
  memcpy(dma.in[slot], v, BN_WORDS * sizeof(uint32_t));
}

static void load_point(int slot, const ec_point_t *p) {
  load(slot + 0, p->x);
  load(slot + 1, p->y);
  load(slot + 2, p->z);
  load(slot + 3, p->t);
}

// Start an op on the words in dma.in, wait for it, leave the hardware idle again.
static void run(uint32_t op) {
  hw_write(REG_RXADDR, hw_dma_addr(dma.in));
  hw_write(REG_TXADDR, hw_dma_addr(dma.out));
  hw_write(REG_COMMAND, (op << 8) | 1u);

  uint32_t status;
  do {
    status = hw_read(REG_STATUS);
  } while ((status & STATUS_DONE) == 0);

  error_seen |= status & (STATUS_DMAERR | STATUS_BADOP);
  last_cycles = hw_read(REG_CYCLES);
  total_cycles += last_cycles;

  hw_write(REG_COMMAND, 0);
  while ((hw_read(REG_STATUS) & STATUS_IDLE) == 0)
    ;
}

static void run_single(uint32_t op, bn_t r, const bn_t a, const bn_t b, const bn_t m) {
  load(0, a);
  load(1, b);
  load(2, m);
  run(op);
  memcpy(r, dma.out[0], BN_WORDS * sizeof(uint32_t));
}

void hw_mont_mul(bn_t r, const bn_t a, const bn_t b, const bn_t m) { run_single(OP_MONT, r, a, b, m); }
void hw_mod_add (bn_t r, const bn_t a, const bn_t b, const bn_t m) { run_single(OP_MODADD, r, a, b, m); }
void hw_mod_sub (bn_t r, const bn_t a, const bn_t b, const bn_t m) { run_single(OP_MODSUB, r, a, b, m); }

static void read_point(ec_point_t *r) {
  memcpy(r->x, dma.out[0], BN_WORDS * sizeof(uint32_t));
  memcpy(r->y, dma.out[1], BN_WORDS * sizeof(uint32_t));
  memcpy(r->z, dma.out[2], BN_WORDS * sizeof(uint32_t));
  memcpy(r->t, dma.out[3], BN_WORDS * sizeof(uint32_t));
}

void hw_ec_add(ec_point_t *r, const ec_point_t *p, const ec_point_t *e) {
  load(0, curve_q);
  load(1, curve_kR);
  load_point(2, p);
  load_point(6, e);
  run(OP_ECADD);
  read_point(r);
}

void hw_ec_mult(ec_point_t *r, const uint32_t *k, const ec_point_t *p) {
  load(0, curve_q);
  load(1, curve_kR);
  load_point(2, p);
  load(6, k);
  run(OP_ECMUL);
  read_point(r);
}

uint32_t hw_last_cycles(void)        { return last_cycles; }
uint32_t hw_total_cycles(void)       { return total_cycles; }
void     hw_total_cycles_reset(void) { total_cycles = 0; }
uint32_t hw_error_seen(void)         { return error_seen; }

int bn_equal(const bn_t a, const bn_t b) {
  return memcmp(a, b, BN_WORDS * sizeof(uint32_t)) == 0;
}

void bn_copy(bn_t r, const bn_t a) {
  memcpy(r, a, BN_WORDS * sizeof(uint32_t));
}

int bn_bit(const bn_t a, int i) {
  return (a[i / 32] >> (i % 32)) & 1u;
}
