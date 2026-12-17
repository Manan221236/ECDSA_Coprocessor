// ECDSA on the coprocessor, board test for the report.
//   1. Single operations: one Montgomery multiplication, modular addition, EC addition
//   2. For each seed 2026.1 to 2026.10 (testvectors_seeds.c, python3 gen_sw_vectors.py <seeds>):
//      verify the golden signature and verify it with a tampered message (must be rejected).
// Only verification is done: the project asks for ECDSA verify, there is no signing.
// Ends with ALL TESTS PASSED or the number of failures.
// "CPU cycles" is the ARM counter CCNT (650 MHz), the project's time metric.
// "core cycles" is the FPGA cycle counter in ecdsa.v (100 MHz), without DMA and software.
#ifdef COSIM
#include "cosim_stubs.h"
#else
#include "common.h"
#endif

#include "ecdsa_hw.h"
#include "ecdsa_sw.h"
#include "hw_if.h"
#include "testvectors_seeds.h"

static int failures = 0;

// Static so the 8 KiB default stack is no concern.
static ec_point_t C, Cp, R;
static bn_t tampered, out;

static void check(const char *what, int ok) {
  xil_printf("  [%s] %s\r\n", ok ? "PASS" : "FAIL", what);
  if (!ok)
    failures++;
}

static void print_op(const char *name, uint32_t cpu) {
  xil_printf("  %s: %u core cycles, %u CPU cycles\r\n",
             name, (unsigned int)hw_last_cycles(), (unsigned int)cpu);
}

// Times one verify; returns 1 if the signature is valid.
static int timed_verify(const char *what, const bn_t m, const ec_point_t *k, const bn_t rr,
                        const bn_t ss, const ec_point_t *pub) {
  hw_total_cycles_reset();
  uint32_t t0 = cpu_cycles();
  int valid = ecdsa_verify(m, k, rr, ss, pub, &C, &Cp, NULL);
  uint32_t t1 = cpu_cycles();
  xil_printf("  %s: %s, %u CPU cycles, %u core cycles\r\n", what, valid ? "True" : "False",
             (unsigned int)(t1 - t0), (unsigned int)hw_total_cycles());
  return valid;
}

int main(void) {
  init_platform();
  init_performance_counters(0);

  // ------------------------------------------------ 1. single operations
  xil_printf("\r\nSingle operations\r\n");
  uint32_t t0 = cpu_cycles();
  hw_mont_mul(out, curve_G.x, curve_G.y, curve_q);
  print_op("Montgomery multiplication", cpu_cycles() - t0);

  t0 = cpu_cycles();
  hw_mod_add(out, curve_G.x, curve_G.y, curve_q);
  print_op("modular addition", cpu_cycles() - t0);

  t0 = cpu_cycles();
  hw_ec_add(&R, &curve_G, &curve_G);
  print_op("EC addition", cpu_cycles() - t0);

  // ------------------------------------------------ 2. seeds
  for (int i = 0; i < NUM_SEED_VECTORS; i++) {
    const seed_vector_t *v = &seed_vectors[i];
    xil_printf("\r\nSeed %s\r\n", v->seed);

    // Golden signature, then the same signature with a changed message
    check("valid signature accepted",
          timed_verify("verify", v->msg, &v->K, v->r, v->sig_s, &v->pub));
    bn_copy(tampered, v->msg);
    tampered[0] ^= 1;
    check("tampered message rejected",
          !timed_verify("verify, tampered message", tampered, &v->K, v->r, v->sig_s, &v->pub));
  }

  check("no DMA error or unknown op seen", hw_error_seen() == 0);
  if (failures == 0)
    xil_printf("\r\nALL TESTS PASSED\r\n");
  else
    xil_printf("\r\n%d TESTS FAILED\r\n", failures);

  cleanup_platform();
  return failures != 0;
}
