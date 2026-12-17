// Host-side stand-ins for the Xilinx headers used by main.c. Host PC only.
#ifndef COSIM_STUBS_H_
#define COSIM_STUBS_H_
#include <stdint.h>
#include <stdio.h>
#define xil_printf printf
#define init_platform() ((void)0)
#define cleanup_platform() ((void)0)
#define init_performance_counters(x) ((void)0)
#endif
