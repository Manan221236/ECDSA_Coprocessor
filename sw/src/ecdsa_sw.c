#include "ecdsa_sw.h"
#include "hw_if.h"
#include "testvectors_seeds.h"

#include <stddef.h>

int ecdsa_verify(const bn_t m, const ec_point_t *K, const bn_t r, const bn_t s,
                 const ec_point_t *P, ec_point_t *C, ec_point_t *C_prime,
                 verify_timing_t *timing) {
  static ec_point_t Q, L;                // static: keep the stack small
  bn_t lhs, rhs;

  uint32_t t0 = cpu_cycles();
  hw_ec_mult(&Q, m, &curve_G);           // Q = m*G
  uint32_t t1 = cpu_cycles();
  hw_ec_mult(&L, r, P);                  // L = r*P
  uint32_t t2 = cpu_cycles();
  hw_ec_add(C, &Q, &L);                  // C = Q + L
  uint32_t t3 = cpu_cycles();
  hw_ec_mult(C_prime, s, K);             // C' = s*K
  uint32_t t4 = cpu_cycles();

  // C.x*C'.z == C.z*C'.x mod q. Multiplying both sides by R^-1 changes nothing,
  // so the Montgomery product can do the comparison.
  hw_mont_mul(lhs, C->x, C_prime->z, curve_q);
  hw_mont_mul(rhs, C->z, C_prime->x, curve_q);
  int valid = bn_equal(lhs, rhs);
  uint32_t t5 = cpu_cycles();

  if (timing != NULL) {
    timing->q       = t1 - t0;
    timing->l       = t2 - t1;
    timing->c       = t3 - t2;
    timing->c_prime = t4 - t3;
    timing->check   = t5 - t4;
  }
  return valid;
}
