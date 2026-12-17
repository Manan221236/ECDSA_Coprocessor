// ecdsa_hw.h -- driver for the coprocessor: one function per hardware operation.
#ifndef ECDSA_HW_H_
#define ECDSA_HW_H_

#include <stdint.h>

#define BN_WORDS 12                      // 384 bits, little-endian words

typedef uint32_t bn_t[BN_WORDS];

typedef struct {
  bn_t x, y, z, t;                       // extended coordinates (Montgomery domain)
} ec_point_t;

// Single operations. Result may alias the inputs. m is any odd modulus < 2^377.
void hw_mont_mul(bn_t r, const bn_t a, const bn_t b, const bn_t m);  // a*b*2^-377 mod m (b < m)
void hw_mod_add (bn_t r, const bn_t a, const bn_t b, const bn_t m);  // a+b mod m (a,b < m)
void hw_mod_sub (bn_t r, const bn_t a, const bn_t b, const bn_t m);  // a-b mod m (a,b < m)

// Curve operations, q and kR come from testvectors_seeds.c.
void hw_ec_add (ec_point_t *r, const ec_point_t *p, const ec_point_t *e);  // r = p + e
void hw_ec_mult(ec_point_t *r, const uint32_t *k, const ec_point_t *p);    // r = k*p, k < 2^256

// Core (FPGA) cycles of the last operation, DMA excluded.
uint32_t hw_last_cycles(void);
// Sum of core cycles since the last reset of the counter below.
uint32_t hw_total_cycles(void);
void     hw_total_cycles_reset(void);
// Sticky flag: nonzero if any op so far ended with dma_error or bad_op set.
uint32_t hw_error_seen(void);

// Word helpers
int  bn_equal(const bn_t a, const bn_t b);
void bn_copy(bn_t r, const bn_t a);
int  bn_bit(const bn_t a, int i);

#endif /* ECDSA_HW_H_ */
