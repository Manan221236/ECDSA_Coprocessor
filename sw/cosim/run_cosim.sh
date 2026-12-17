#!/bin/bash
# Build and run the C/RTL co-simulation with xsim's C API (host PC only, no board needed).
# The real sw/src C code runs against the RTL. Source the Vivado 2023.1 settings first.
# Usage: run_cosim.sh [build dir]       Takes a while: the program simulates ~8M FPGA cycles.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
SW="$HERE/../src"; RTL="$HERE/../../hw/rtl"
OUT="${1:-/tmp/ecdsa_cosim_$USER}"
XSI="$XILINX_VIVADO/examples/xsim/verilog/xsi/counter"
mkdir -p "$OUT"; cd "$OUT"
xvlog -nolog "$HERE/cosim_top.v" "$RTL/ecdsa/ecdsa.v" "$RTL/ecdsa/interfacer.v" "$RTL/ecdsa/ec_mult.v" \
  "$RTL/ecdsa/ec_add.v" "$RTL/adder/adder.v" "$RTL/adder/modadder.v" "$RTL/montgomery/montgomery.v" | grep -E "ERROR|Built" || true
xelab -nolog -debug off --relax -dll -s cosim work.cosim_top  | grep -E "ERROR|Built"
CF="-std=gnu11 -O2 -Wall -DCOSIM -I$HERE -I$SW"
gcc $CF -Dmain=app_main -c "$SW/main.c" -o c_main.o
gcc $CF -c "$SW/ecdsa_hw.c"          -o c_ecdsa_hw.o
gcc $CF -c "$SW/ecdsa_sw.c"          -o c_ecdsa_sw.o
gcc $CF -c "$SW/testvectors_seeds.c" -o c_seeds.o
g++ -O2 -std=c++11 -DCOSIM -I"$SW" -I"$XSI" -I"$XILINX_VIVADO/data/xsim/include" \
  "$HERE/sim_main.cpp" "$XSI/xsi_loader.cpp" c_main.o c_ecdsa_hw.o c_ecdsa_sw.o c_seeds.o -ldl -lrt -o cosim_run
LD_LIBRARY_PATH="$XILINX_VIVADO/lib/lnx64.o:$LD_LIBRARY_PATH" ./cosim_run xsim.dir/cosim/xsimk.so
