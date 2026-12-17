// ecdsa_sw.h -- ECDSA verification in software on top of the hardware operations.
#ifndef ECDSA_SW_H_
#define ECDSA_SW_H_

#include "ecdsa_hw.h"

// CPU cycles of each verification step (see cpu_cycles() in hw_if.h).
typedef struct {
  uint32_t q, l, c, c_prime, check;
} verify_timing_t;

// Algorithm 3, Verify Signature. r is K.x reduced mod n.
// Returns 1 if the signature is valid. C and C_prime receive the intermediate points.
// timing may be NULL.
int ecdsa_verify(const bn_t m, const ec_point_t *K, const bn_t r, const bn_t s,
                 const ec_point_t *P, ec_point_t *C, ec_point_t *C_prime,
                 verify_timing_t *timing);

#endif /* ECDSA_SW_H_ */
