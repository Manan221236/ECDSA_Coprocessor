// hw_if.h -- lowest layer: CSR access, DMA addresses, CPU cycle counter.
//
// On the board these touch the real hardware. With -DCOSIM (sw/cosim, host PC only)
// the same driver and ECDSA code talk to the simulated RTL instead.
//
// This file deliberately does not include common.h: platform/performance.h defines a global
// (time_start), which breaks the link under GCC 12 if two .c files include it.
#ifndef HW_IF_H_
#define HW_IF_H_

#include <stdint.h>

// Register indices, see hw/rtl/ecdsa/ecdsa.v
#define REG_COMMAND 0   // write: bit 0 start, bits 11:8 op
#define REG_RXADDR  1   // write: input block
#define REG_TXADDR  2   // write: output block
#define REG_STATUS  0   // read : {bad_op, busy, dma_error, idle, done}
#define REG_CYCLES  1   // read : core cycles of the last op
#define REG_DEBUG   2   // read : FSM state

#define STATUS_DONE   (1u << 0)
#define STATUS_IDLE   (1u << 1)
#define STATUS_DMAERR (1u << 2)
#define STATUS_BUSY   (1u << 3)
#define STATUS_BADOP  (1u << 4)

#ifdef COSIM

void     hw_write(int idx, uint32_t value);
uint32_t hw_read(int idx);
uint32_t hw_dma_addr(const void *p);
uint32_t cpu_cycles(void);

#else

#define HW_BASE 0x40400000u

static inline void hw_write(int idx, uint32_t value) {
  ((volatile uint32_t *)HW_BASE)[idx] = value;
}

static inline uint32_t hw_read(int idx) {
  return ((volatile uint32_t *)HW_BASE)[idx];
}

// DMA goes through the coherent ACP port: physical == virtual here, no cache maintenance needed.
static inline uint32_t hw_dma_addr(const void *p) {
  return (uint32_t)p;
}

// CCNT: counts Cortex-A9 cycles (650 MHz), NOT FPGA cycles.
static inline uint32_t cpu_cycles(void) {
  uint32_t value;
  __asm__ volatile ("MRC p15, 0, %0, c9, c13, 0\t\n" : "=r"(value));
  return value;
}

#endif

#endif /* HW_IF_H_ */
