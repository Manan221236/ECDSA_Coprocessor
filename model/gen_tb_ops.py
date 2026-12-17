#!/usr/bin/env python3
"""Generate hw/tb/ecdsa/tb_ecdsa_ops.v from the golden models.

The testbench drives the real CSR + DMA path of tb_ecdsa_project_wrapper and checks
every op of ecdsa.v against HW.py (cross-checked with SW.py here).

Run from the model folder:   python3 gen_tb_ops.py
Parameter LEVEL of the testbench:  0 = short ops only, 1 = + one 253-bit scalar mult (default),
                                   2 = + complete ECDSA verify for seed 2026
"""
import random
import helpers, curves, HW, SW

q, n, k_curve = curves.q, curves.groupOrder, curves.k
R = 2 ** 377
KR = k_curve * R % q
OUT = "../hw/tb/ecdsa/tb_ecdsa_ops.v"

G = helpers.affineToExtended(curves.Gedwres)

# ------------------------------------------------------------------ seed 2026 vectors
# Same draws as "python testvectors.py <mode> 2026", so the values match that script.
def seed2026_mod():                         # multiplication / modadder / modsubtractor
    helpers.setSeed("2026")
    M = helpers.getModulus(377)
    A = helpers.getRandomInt(377) % M
    B = helpers.getRandomInt(377) % M
    return A, B, M

def seed2026_ecadd():                       # EC_add
    helpers.setSeed("2026")
    s1 = helpers.getRandomInt(253) % n
    s2 = helpers.getRandomInt(253) % n
    return SW.EC_scalar_mult(s1, G), SW.EC_scalar_mult(s2, G)

def seed2026_ecmul():                       # EC_mult
    helpers.setSeed("2026")
    s1 = helpers.getRandomInt(253) % n
    P = SW.EC_scalar_mult(s1, G)
    s2 = helpers.getRandomInt(253) % n
    return s2, P

A26, B26, M26 = seed2026_mod()
P26a, P26b = seed2026_ecadd()
S26, P26m = seed2026_ecmul()

random.seed("gen_tb_ops")


def rnd(m):
    return random.randrange(0, m)


def h(v):
    return f"1024'h{v:x}"


lines = []
emit = lines.append


def mont(a, b, m):
    e = HW.MontMul(a, b, m)      # asserts against the closed form internally
    emit(f"    w[0]={h(a)}; w[1]={h(b)}; w[2]={h(m)}; x[0]={h(e)}; run_op(OP_MONT, 3, 1, \"MONT\");")


def mod(op, a, b, m):
    e = (a + b) % m if op == "OP_MODADD" else (a - b) % m
    name = op[3:]
    emit(f"    w[0]={h(a)}; w[1]={h(b)}; w[2]={h(m)}; x[0]={h(e)}; run_op({op}, 3, 1, \"{name}\");")


def load_point(P, base):
    return " ".join(f"w[{base+i}]={h(P[i])};" for i in range(4))


def load_exp(Pt):
    return " ".join(f"x[{i}]={h(Pt[i])};" for i in range(4))


def ecadd(P, E):
    r = HW.EC_addition(P, E)
    assert r == SW.EC_addition(P, E)
    emit(f"    w[0]=Q; w[1]=KR; {load_point(P, 2)}\n    {load_point(E, 6)}\n    {load_exp(r)}\n"
         f"    run_op(OP_ECADD, 10, 4, \"ECADD\");")
    return r


def ecmul(s, P):
    r = HW.EC_scalar_mult(s, P)
    assert r == SW.EC_scalar_mult(s, P)
    emit(f"    w[0]=Q; w[1]=KR; {load_point(P, 2)} w[6]={h(s)};\n    {load_exp(r)}\n"
         f"    run_op(OP_ECMUL, 7, 4, \"ECMUL\");")
    return r


# ------------------------------------------------------------------ short ops
emit("    $display(\"--- seed 2026 (testvectors.py multiplication / modadder / modsubtractor / EC_add 2026) ---\");")
mont(A26, B26, M26)
mod("OP_MODADD", A26, B26, M26)
mod("OP_MODSUB", A26, B26, M26)
ecadd(P26a, P26b)

modulus2 = helpers.getModulus(377)
emit("    $display(\"--- MONT ---\");")
mont(rnd(q), rnd(q), q)
mont(0, rnd(q), q)
mont(q - 1, q - 1, q)
mont(R % q, 0x1234567, q)
mont(rnd(modulus2), rnd(modulus2), modulus2)
mont(rnd(n), rnd(n), n)                     # 253-bit modulus, used by the signer
mont(R - 1, R * R % n, n)                   # a >= m, used for reduction mod n

emit("    $display(\"--- MODADD / MODSUB ---\");")
for m in (q, n, modulus2):
    a, b = rnd(m), rnd(m)
    mod("OP_MODADD", a, b, m)
    mod("OP_MODSUB", a, b, m)
    mod("OP_MODSUB", b, a, m)
mod("OP_MODADD", q - 1, 1, q)
mod("OP_MODADD", q - 1, q - 1, q)
mod("OP_MODADD", 0, 0, q)
mod("OP_MODSUB", 0, 1, q)
mod("OP_MODSUB", q - 1, q - 1, q)

emit("    $display(\"--- ECADD ---\");")
s1, s2 = helpers.getRandomInt(253) % n, helpers.getRandomInt(253) % n
P1, P2 = SW.EC_scalar_mult(s1, G), SW.EC_scalar_mult(s2, G)
O = (0, 1, 1, 0)
ecadd(P1, P2)
ecadd(P1, P1)
ecadd(O, P1)
ecadd(G, G)

emit("    $display(\"--- ECMUL short ---\");")
for s in (1, 2, 3, 5, 0xb5):
    ecmul(s, P1)
ecmul(helpers.getRandomInt(16), G)

# order must not matter: run a multiplication right after an EC op, and the reverse
emit("    $display(\"--- op switching ---\");")
mont(rnd(q), rnd(q), q)
ecadd(P2, P1)
mod("OP_MODADD", rnd(q), rnd(q), q)
mont(rnd(n), rnd(n), n)
ecadd(P1, P2)
short_ops = lines[:]
lines.clear()

# ------------------------------------------------------------------ one long scalar
ecmul(S26, P26m)                            # testvectors.py EC_mult 2026
long_ops = lines[:]
lines.clear()

# ------------------------------------------------------------------ full ECDSA, seed 2026
random.seed("2026")                       # same draws as testvectors.py ECDSA_verify 2026
p = helpers.getRandomInt(253) % n
pub = SW.EC_scalar_mult(p, G)
msg = helpers.getRandomInt(253) % n
K, s = SW.ecdsa_sign(p, msg)
valid, C, Cp, r = SW.ecdsa_verify(msg, (K, s), pub)
assert valid

Q_ = ecmul(msg, G)
L_ = ecmul(r, pub)
C_ = ecadd(Q_, L_)
assert C_ == C
Cp_ = ecmul(s, K)
assert Cp_ == Cp
lhs = C[0] * Cp[2] * pow(R, -1, q) % q
mont(C[0], Cp[2], q)
mont(C[2], Cp[0], q)
assert lhs == C[2] * Cp[0] * pow(R, -1, q) % q
emit("    if (res[0] === res_prev) $display(\"PASS: ECDSA seed 2026, C.x*C'.z == C.z*C'.x\");")
emit("    else begin $display(\"FAIL: ECDSA seed 2026 check\"); errors = errors + 1; end")
ecdsa_ops = lines[:]
lines.clear()

TEMPLATE = r"""`timescale 1ns / 1ps
// AUTO-GENERATED by model/gen_tb_ops.py, do not edit by hand.
// Checks every op of ecdsa.v through the real CSR + DMA path against the golden model HW.py.
// LEVEL: 0 = short ops, 1 = + one 253-bit scalar mult, 2 = + full ECDSA verify for seed 2026.
// In the Vivado GUI use "run all". Memory is only used below 0x2000 (limit of tb_mem).
`define CLK_PERIOD   10
`define CLK_HALF      5
`define RESET_TIME   25

module tb_ecdsa_ops #(parameter LEVEL = 1) ();

  reg           clk         ;
  reg           resetn      ;
  wire [3:0]    leds        ;

  reg  [16:0]   mem_addr    = 'b0 ;
  reg  [1023:0] mem_din     = 'b0 ;
  wire [1023:0] mem_dout    ;
  reg  [127:0]  mem_we      = 'b0 ;

  reg  [ 11:0] axil_araddr  ;
  wire         axil_arready ;
  reg          axil_arvalid ;
  reg  [ 11:0] axil_awaddr  ;
  wire         axil_awready ;
  reg          axil_awvalid ;
  reg          axil_bready  ;
  wire [  1:0] axil_bresp   ;
  wire         axil_bvalid  ;
  wire [ 31:0] axil_rdata   ;
  reg          axil_rready  ;
  wire [  1:0] axil_rresp   ;
  wire         axil_rvalid  ;
  reg  [ 31:0] axil_wdata   ;
  wire         axil_wready  ;
  reg  [  3:0] axil_wstrb   ;
  reg          axil_wvalid  ;

  tb_ecdsa_project_wrapper dut (
    .clk                 ( clk           ),
    .leds                ( leds          ),
    .resetn              ( resetn        ),
    .s_axi_csrs_araddr   ( axil_araddr   ),
    .s_axi_csrs_arready  ( axil_arready  ),
    .s_axi_csrs_arvalid  ( axil_arvalid  ),
    .s_axi_csrs_awaddr   ( axil_awaddr   ),
    .s_axi_csrs_awready  ( axil_awready  ),
    .s_axi_csrs_awvalid  ( axil_awvalid  ),
    .s_axi_csrs_bready   ( axil_bready   ),
    .s_axi_csrs_bresp    ( axil_bresp    ),
    .s_axi_csrs_bvalid   ( axil_bvalid   ),
    .s_axi_csrs_rdata    ( axil_rdata    ),
    .s_axi_csrs_rready   ( axil_rready   ),
    .s_axi_csrs_rresp    ( axil_rresp    ),
    .s_axi_csrs_rvalid   ( axil_rvalid   ),
    .s_axi_csrs_wdata    ( axil_wdata    ),
    .s_axi_csrs_wready   ( axil_wready   ),
    .s_axi_csrs_wstrb    ( axil_wstrb    ),
    .s_axi_csrs_wvalid   ( axil_wvalid   ),
    .mem_clk             ( clk           ),
    .mem_addr            ( mem_addr      ),
    .mem_din             ( mem_din       ),
    .mem_dout            ( mem_dout      ),
    .mem_en              ( 1'b1          ),
    .mem_rst             (~resetn        ),
    .mem_we              ( mem_we        ));

  initial begin
    clk = 0;
    forever #`CLK_HALF clk = ~clk;
  end

  initial begin
    axil_araddr  <= 'b0;
    axil_arvalid <= 'b0;
    axil_awaddr  <= 'b0;
    axil_awvalid <= 'b0;
    axil_bready  <= 'b0;
    axil_rready  <= 'b0;
    axil_wdata   <= 'b0;
    axil_wstrb   <= 'b0;
    axil_wvalid  <= 'b0;
  end

  initial begin
    resetn = 0;
    #`RESET_TIME
    resetn = 1;
  end

  task reg_read;
    input  [11:0] reg_address;
    output [31:0] reg_data;
    begin
      axil_araddr  <= reg_address;
      axil_arvalid <= 1'b1;
      wait (axil_arready);
      #`CLK_PERIOD;
      axil_arvalid <= 1'b0;
      axil_rready  <= 1'b1;
      wait (axil_rvalid);
      reg_data = axil_rdata;
      #`CLK_PERIOD;
      axil_rready  <= 1'b0;
      #`CLK_PERIOD;
    end
  endtask

  task reg_write;
    input [11:0] reg_address;
    input [31:0] reg_data;
    begin
      axil_awaddr <= reg_address;
      axil_awvalid <= 1'b1;
      axil_wdata  <= reg_data;
      axil_wstrb  <= 4'b1111;
      axil_wvalid <= 1'b1;
      wait (axil_awready);
      #`CLK_PERIOD;
      axil_awvalid <= 1'b0;
      wait (axil_wready);
      #`CLK_PERIOD;
      axil_wvalid <= 1'b0;
      axil_bready <= 1'b1;
      wait (axil_bvalid);
      #`CLK_PERIOD;
      axil_bready <= 1'b0;
      #`CLK_PERIOD;
    end
  endtask

  task mem_write;
    input [  16:0] address;
    input [1023:0] data;
    begin
      mem_addr <= address;
      mem_din  <= data;
      mem_we   <= {128{1'b1}};
      #`CLK_PERIOD;
      mem_we   <= {128{1'b0}};
      #`CLK_PERIOD;
    end
  endtask

  task mem_read;
    input  [  16:0] address;
    output [1023:0] data;
    begin
      mem_addr <= address;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      data = mem_dout;
    end
  endtask

  localparam  COMMAND = 0, RXADDR = 4, TXADDR = 8;
  localparam  STATUS  = 0, CYCLES = 4;
  localparam  MEM_IN  = 17'h0000, MEM_OUT = 17'h1000;

  localparam [3:0] OP_MONT = 4'd0, OP_ECADD = 4'd1, OP_ECMUL = 4'd2, OP_MODADD = 4'd3, OP_MODSUB = 4'd4;

  localparam [1023:0] Q  = 1024'h%(q)x;
  localparam [1023:0] KR = 1024'h%(kr)x;

  reg [1023:0] w [0:9];         // input words
  reg [1023:0] x [0:3];         // expected output words
  reg [1023:0] res [0:3];       // output words read back
  reg [1023:0] res_prev;
  reg [1023:0] junk;
  reg [31:0]   rs, rc;
  integer      i, errors = 0, tests = 0;

  // Run one op; n_in input words from w, n_out output words compared with x.
  task run_op;
    input [3:0]   op;
    input integer n_in;
    input integer n_out;
    input [8*8-1:0] name;
    integer j;
    begin
      tests = tests + 1;
      res_prev = res[0];
      for (j = 0; j < n_in; j = j + 1) mem_write(MEM_IN + 128*j, w[j]);
      // a stale output slot must not be able to pass
      for (j = 0; j < 4; j = j + 1) mem_write(MEM_OUT + 128*j, {1024{1'b1}});

      reg_write(RXADDR, {15'b0, MEM_IN});
      reg_write(TXADDR, {15'b0, MEM_OUT});
      reg_write(COMMAND, {20'b0, op, 8'h01});

      reg_read(STATUS, rs);
      if (rs[3] !== 1'b1 && rs[0] !== 1'b1) begin
        $display("FAIL: test %%0d %%0s: busy not set after start (status %%h)", tests, name, rs);
        errors = errors + 1;
      end
      while (rs[0] !== 1'b1) begin
        repeat (200) @(posedge clk);
        reg_read(STATUS, rs);
      end
      if (rs[2] !== 1'b0 || rs[4] !== 1'b0 || rs[3] !== 1'b0) begin
        $display("FAIL: test %%0d %%0s: bad status at done: %%h", tests, name, rs);
        errors = errors + 1;
      end
      reg_read(CYCLES, rc);

      reg_write(COMMAND, 32'h0);
      reg_read(STATUS, rs);
      while (rs[1] !== 1'b1) reg_read(STATUS, rs);

      for (j = 0; j < 4; j = j + 1) begin
        mem_read(MEM_OUT + 128*j, res[j]);
        if (j < n_out) begin
          if (res[j] !== x[j]) begin
            $display("FAIL: test %%0d %%0s word %%0d\n  got %%h\n  exp %%h", tests, name, j, res[j][383:0], x[j][383:0]);
            errors = errors + 1;
          end
        end else if (res[j] !== {1024{1'b1}}) begin
          $display("FAIL: test %%0d %%0s wrote past its output (word %%0d)", tests, name, j);
          errors = errors + 1;
        end
      end
      $display("test %%0d %%0s: %%0d core cycles", tests, name, rc);
    end
  endtask

  initial begin
    #200;

    // unknown op: immediate done with bad_op, no DMA
    tests = tests + 1;
    reg_write(COMMAND, 32'h00000F01);
    reg_read(STATUS, rs);
    if (rs[0] !== 1'b1 || rs[4] !== 1'b1) begin
      $display("FAIL: unknown op, status %%h", rs); errors = errors + 1;
    end
    reg_write(COMMAND, 32'h0);
    reg_read(STATUS, rs);
    while (rs[1] !== 1'b1) reg_read(STATUS, rs);
    if (rs[4] !== 1'b1) begin
      $display("FAIL: bad_op should stay readable until the next start, status %%h", rs); errors = errors + 1;
    end
    $display("test %%0d unknown op: status ok", tests);

%(short)s

    if (LEVEL >= 1) begin
      $display("--- ECMUL 253-bit ---");
%(long)s
    end

    if (LEVEL >= 2) begin
      $display("--- ECDSA verify, seed 2026: Q, L, C, C', two checks ---");
%(ecdsa)s
    end

    $display("=====================================");
    if (errors == 0) $display("ALL %%0d OPS PASSED (LEVEL %%0d)", tests, LEVEL);
    else             $display("%%0d ERRORS in %%0d OPS (LEVEL %%0d)", errors, tests, LEVEL);
    $display("=====================================");
    $finish;
  end
endmodule
"""

with open(OUT, "w") as f:
    f.write(TEMPLATE % {
        "q": q, "kr": KR,
        "short": "\n".join(short_ops),
        "long": "\n".join(long_ops),
        "ecdsa": "\n".join(ecdsa_ops),
    })
print("wrote", OUT)
print("expected C.x =", hex(C[0]))
