# Results

Final design on a PYNQ-Z2 (XC7Z020), measured on 2026-12-04. The coprocessor runs at 100 MHz and the ARM core at 650 MHz.

- **CPU cycles** come from the ARM cycle counter and include software, register access and DMA.
- **FPGA cycles** come from the coprocessor's own counter and cover the computation only. One FPGA cycle lasts 6.5 CPU cycles.

The raw output is in [reports/board_run.log](../reports/board_run.log).

## Single operations

| Operation | FPGA cycles | CPU cycles | Interface overhead |
|---|---:|---:|---:|
| Montgomery multiplication | 106 | 3,807 | 81.9% |
| Modular addition | 10 | 2,117 | 96.9% |
| Point addition | 343 | 7,264 | 69.3% |

## Signature verification

| Seed | FPGA cycles | CPU cycles | Time | Interface overhead |
|---|---:|---:|---:|---:|
| **2026.1** | **390,687** | **2,561,191** | **3.940 ms** | 0.85% |
| 2026.2 | 394,449 | 2,585,003 | 3.977 ms | 0.82% |
| 2026.3 | 396,843 | 2,600,592 | 4.001 ms | 0.81% |
| 2026.4 | 396,843 | 2,600,514 | 4.001 ms | 0.81% |
| 2026.5 | 381,453 | 2,500,490 | 3.847 ms | 0.84% |
| 2026.6 | 393,081 | 2,576,111 | 3.963 ms | 0.82% |
| 2026.7 | 398,895 | 2,613,809 | 4.021 ms | 0.80% |
| 2026.8 | 391,029 | 2,562,755 | 3.943 ms | 0.82% |
| 2026.9 | 391,371 | 2,564,985 | 3.946 ms | 0.82% |
| 2026.10 | 390,687 | 2,560,647 | 3.939 ms | 0.83% |

The time varies with the number of 1 bits in the scalars. Every valid signature was accepted, and the same signature with one message bit flipped was rejected for every seed. FPGA cycle counts on the board match the co-simulation exactly.

## Area

Routed design, from [utilization_hierarchical.rpt](../reports/utilization_hierarchical.rpt) and [utilization.rpt](../reports/utilization.rpt).

| Block | LUTs | Flip-flops |
|---|---:|---:|
| Montgomery multiplier `u_m0` | 7,095 | 3,421 |
| Montgomery multiplier `u_m1` | 7,623 | 3,421 |
| Montgomery multiplier `u_m2` | 6,903 | 3,421 |
| Modular adder | 1,529 | 3,781 |
| Control and operand registers | 1,760 | 9,915 |
| AXI interconnects, interface and reset | 1,435 | 1,819 |
| **Whole design** | **26,343** | **25,778** |

The LUT rows add up to 2 more than the total because of rounding in the hierarchical report. No DSP blocks or block RAM are used.

## Timing

All constraints are met at 100 MHz, with a worst setup slack of 0.128 ns and a worst hold slack of 0.031 ns. See [timing_summary.rpt](../reports/timing_summary.rpt).

The multiplier loop is not what limits the clock. The critical path is a control path, from the operation register to an adder select in the third multiplier. It takes 9.366 ns, and 81% of that is routing. The worst path inside the carry-save loop has 1.292 ns of slack ([multiplier_loop_timing.rpt](../reports/multiplier_loop_timing.rpt)).
