# ECDSA Verification Coprocessor on a Zynq-7000

A hardware/software codesign that verifies ECDSA signatures over the 377-bit curve BLS12-377. An ARM Cortex-A9 runs the protocol in C, and a Verilog coprocessor in the FPGA fabric does the elliptic-curve arithmetic.

Runs on a PYNQ-Z2 board (XC7Z020). Built for the Design of Digital Platforms course at KU Leuven.

| Result on the board | |
|---|---|
| Full signature verification | **3.94 ms** (2,561,191 CPU cycles) |
| Improvement over our first working version | **13.4x** fewer CPU cycles |
| 377-bit Montgomery multiplication | **106** FPGA cycles (was 1,526) |
| Elliptic-curve point addition | **343** FPGA cycles (was 4,645) |
| Area | 26,343 LUTs (49.5%), 25,778 flip-flops (24.2%), no DSP or block RAM |
| Functional check | 10 valid signatures accepted, 10 tampered messages rejected |

## Architecture

![Architecture: the ARM core drives the coprocessor through AXI registers and a 1024-bit DMA](docs/images/architecture.svg)

**Where the split is.** Verification needs three scalar multiplications, one point addition and a final comparison. Each scalar multiplication is a single call from C, with the whole loop running in hardware. This matters because one call costs a few thousand CPU cycles of register and DMA traffic. For a lone Montgomery multiplication that is 82% of the time. Over a full verification it is below 1%.

**Montgomery multiplier.** The running sum is kept in carry-save form, so the loop has no carry chain. Four radix-2 iterations are chained in each clock cycle, and the 377-bit loop finishes in 94 cycles. A 2-stage 380-bit adder is needed only before and after the loop. The datapath is drawn in [docs/architecture.md](docs/architecture.md#montgomery-multiplier).

**Point addition.** Three multipliers work in parallel on the nine products of an extended twisted Edwards addition, in three batches. One pipelined modular adder handles the nine additions and subtractions and accepts a new one every cycle.

**One datapath, five operations.** Montgomery multiplication, modular addition, modular subtraction, point addition and scalar multiplication are all available from C and share the same multipliers. The register map is in [docs/architecture.md](docs/architecture.md).

## How it got 13x faster

The clock stayed at 100 MHz throughout. Every gain came from needing fewer cycles.

| Multiplier design | Cycles per multiplication | Cycles per point addition | Verification | LUTs |
|---|---:|---:|---:|---:|
| One shared multiplier, 4 interleaved lanes | 1,526 (up to 4 products) | 4,645 | 52.8 ms | 13,259 |
| Three parallel multipliers, 2-stage adder | 766 | 2,359 | 26.8 ms | 15,325 |
| Single-cycle adder in the loop (tried, not kept) | 385 | 1,216 | 14.0 ms (simulated) | 15,562 |
| Carry-save loop, 2 bits per cycle | 200 | 661 | 7.6 ms | 21,587 |
| Carry-save loop, 4 bits per cycle | 106 | 379 | 4.35 ms | 26,169 |
| **Tighter point addition schedule (final)** | **106** | **343** | **3.94 ms** | **26,343** |

The 14.0 ms and 7.6 ms rows used a different test signature from the others. The reasoning behind each step is in [docs/design-evolution.md](docs/design-evolution.md).

## Verification

- **Golden model:** Python models of the arithmetic and of ECDSA generate every test vector.
- **Testbenches:** one for each block, plus one that drives all five operations through the real register and DMA path.
- **Co-simulation:** the same C code that runs on the board also runs on a PC against the simulated RTL.
- **Board:** all 10 test signatures gave the same result and the same FPGA cycle count as the co-simulation.

Full measurements are in [docs/results.md](docs/results.md), and the Vivado reports and board log are in [reports/](reports/).

## Repository layout

```
hw/
  rtl/         adder, montgomery, ecdsa (ec_add, ec_mult, top level, AXI interface)
  tb/          testbenches
  tcl/         Vivado project, block design and constraints
sw/
  src/         C driver, ECDSA verification and board test program
  cosim/       C and RTL co-simulation
  tcl/         Vitis project script
model/         Python golden models and test vector generators
docs/          architecture, design evolution, results
reports/       timing, area and board log of the final design
```

Good places to start reading: [montgomery.v](hw/rtl/montgomery/montgomery.v), [ec_add.v](hw/rtl/ecdsa/ec_add.v) and [ecdsa_sw.c](sw/src/ecdsa_sw.c).

## Running it

**Simulate a block, no Vivado needed.** With [Icarus Verilog](https://github.com/steveicarus/iverilog) installed, this runs the point addition testbench in a few seconds:

```bash
iverilog -g2012 -s tb_ec_add -o tb_ec_add.vvp \
  hw/tb/ecdsa/tb_ec_add.v hw/rtl/ecdsa/ec_add.v \
  hw/rtl/montgomery/montgomery.v hw/rtl/adder/adder.v hw/rtl/adder/modadder.v
vvp tb_ec_add.vvp
```

Each of the three additions should print `result_ok   =1`.

**Build for the board.** This needs Vivado and Vitis 2023.1 with the PYNQ-Z2 board files.

1. Source the Vivado and Vitis settings scripts.
2. In `hw/`, run `make ecdsa` and then `make open`. Generate the bitstream in Vivado and close the project.
3. In `hw/`, run `make hw_export`.
4. In `sw/`, run `make build` and then `make open`. Clean and rebuild `sw_design` in Vitis, because the first build happens before the sources are linked in.
5. Run it on the board with a serial console open. The output should end with `ALL TESTS PASSED`.

**Co-simulate.** With the Vivado settings sourced, run `sw/cosim/run_cosim.sh`.

## Scope

This is a course project, not a production crypto library. It verifies signatures but does not create them. Messages are supplied as integers, without a hashing step, and `r` is supplied already reduced modulo the group order. Scalar multiplication is not constant-time. That is acceptable here because verification uses only public values, but it must not be reused with secret keys.

## Credits

Group project by Manan Kumar Singh, Rishit Mukherjee and Cheryl M. Joyce.

We wrote the first Montgomery multiplier by hand. For the later versions we chose the design approach, and Claude Code wrote the code. We simulated and ran all of it on the board ourselves. Claude also helped with the diagrams and documentation.

The course provided the project framework: the AXI interface (`interfacer.v`), the simulation memory (`tb_mem.v`), the block design and build scripts, the board support code and the base Python models.
