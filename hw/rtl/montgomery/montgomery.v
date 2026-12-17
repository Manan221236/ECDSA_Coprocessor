`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// montgomery: carry-save Montgomery multiplier, 4 iterations per cycle
// (radix 2 algorithm, R = 2^377).
//
// C is kept in redundant form C = S + K, so one radix-2 iteration is a single
// 3:2 compressor layer without a carry chain:
//   X  = a_i ? (q ? B+M : B) : (q ? M : 0),   q = C[0] ^ (a_i & B[0])
//   S' = (S ^ K ^ X) >> 1        (bit 0 of S^K^X is 0 because C+X is even)
//   K' = maj(S, K, X)            (the carries, already divided by 2)
// Four such layers are chained in every LOOP cycle (bits a_i .. a_i+3).
// 377 = 1 + 4*94: iteration 0 starts from C = 0, so it reduces to S = X0/2,
// K = 0 and is done while loading (BMCAP). The other 376 bits take 94 LOOP
// cycles. q of layers 2..4 only depends on a few low bits of S and K, so only
// small logic cones sit in front of the wide X selects.
// The 2-stage adder (2 cycles latency) is only used for B+M before the loop and
// for S+K and C-M after it, so its carry chain stays out of the critical path.
//
// Sequence: SETUP(B+M) -> BMW -> BMCAP(iteration 0) -> LOOP x94 -> FSUM(S+K)
//           -> FSW -> FSUB(C-M) -> FBW -> FCAP(select C or C-M, pulse done).
// done rises 103 cycles after the start pulse, every time.
//  - in_a and in_b are latched on start and may change afterwards.
//  - in_m is NOT latched: it must stay stable from start until done.
//  - A start while busy is ignored.
//  - result stays valid after done until the next start finishes.
// Requires in_a, in_b < in_m: then C < 2M < 2^378 throughout.
//------------------------------------------------------------------------------
module montgomery (
  input  wire         clk,
  input  wire         resetn,
  input  wire         start,
  input  wire [376:0] in_a,
  input  wire [376:0] in_b,
  input  wire [376:0] in_m,                  // odd, < 2^377
  output reg  [376:0] result,
  output reg          done,
  output wire         busy
);
  localparam S_IDLE  = 4'd0,
             S_SETUP = 4'd1,                 // issue B+M
             S_BMW   = 4'd2,                 // adder stage 2
             S_BMCAP = 4'd3,                 // B+M valid: capture it, do iteration 0
             S_LOOP  = 4'd4,                 // 4 iterations per cycle
             S_FSUM  = 4'd5,                 // issue S+K
             S_FSW   = 4'd6,                 // adder stage 2
             S_FSUB  = 4'd7,                 // C valid: capture it, issue C-M
             S_FBW   = 4'd8,                 // adder stage 2
             S_FCAP  = 4'd9;                 // C-M valid: pick result, pulse done

  localparam W = 378;                        // S, K, X width (C < 2^378)

  reg [3:0]   st;
  reg [376:0] a_reg;                         // shifts right 4 bits per LOOP cycle
  reg [376:0] b_reg;
  reg [W-1:0] bm_reg;                        // B+M
  reg [W-1:0] s_reg, k_reg;                  // C = S + K
  reg [7:0]   cnt;

  // Stage 1 X selects (one-hot, registered) and the stage 2..4 bits of A.
  // They fan out to every bit, so let Vivado replicate them.
  (* max_fanout = 40 *) reg sel1_b;          // stage 1: X = B
  (* max_fanout = 40 *) reg sel1_m;          // stage 1: X = M
  (* max_fanout = 40 *) reg sel1_bm;         // stage 1: X = B+M
  (* max_fanout = 40 *) reg a2_r;            // stage 2: a_(i+1)
  (* max_fanout = 40 *) reg a3_r;            // stage 3: a_(i+2)
  (* max_fanout = 40 *) reg a4_r;            // stage 4: a_(i+3)

  wire [W-1:0] vb = {1'b0, b_reg};
  wire [W-1:0] vm = {1'b0, in_m};

  // ------------------------------------------------------- CSA stage 1 (a_i)
  wire [W-1:0] x1 = ({W{sel1_b}}  & vb)
                  | ({W{sel1_m}}  & vm)
                  | ({W{sel1_bm}} & bm_reg);
  wire [W-1:0] t1 = s_reg ^ k_reg ^ x1;
  wire [W-1:0] s1 = {1'b0, t1[W-1:1]};
  wire [W-1:0] k1 = (s_reg & k_reg) | (s_reg & x1) | (k_reg & x1);

  // --------------------------------------------------- CSA stage 2 (a_i+1)
  // q2 only depends on the low bits of stage 1. The two candidates for X2 are
  // known at the start of the cycle; q2 only picks one of them.
  wire         q2  = s1[0] ^ k1[0] ^ (a2_r & b_reg[0]);
  wire [W-1:0] x2n = a2_r ? vb     : {W{1'b0}};  // q2 = 0
  wire [W-1:0] x2q = a2_r ? bm_reg : vm;         // q2 = 1
  wire [W-1:0] x2  = q2 ? x2q : x2n;
  wire [W-1:0] t2  = s1 ^ k1 ^ x2;
  wire [W-1:0] s2  = {1'b0, t2[W-1:1]};
  wire [W-1:0] k2  = (s1 & k1) | (s1 & x2) | (k1 & x2);

  // --------------------------------------------------- CSA stage 3 (a_i+2)
  wire         q3  = s2[0] ^ k2[0] ^ (a3_r & b_reg[0]);
  wire [W-1:0] x3n = a3_r ? vb     : {W{1'b0}};
  wire [W-1:0] x3q = a3_r ? bm_reg : vm;
  wire [W-1:0] x3  = q3 ? x3q : x3n;
  wire [W-1:0] t3  = s2 ^ k2 ^ x3;
  wire [W-1:0] s3  = {1'b0, t3[W-1:1]};
  wire [W-1:0] k3  = (s2 & k2) | (s2 & x3) | (k2 & x3);

  // --------------------------------------------------- CSA stage 4 (a_i+3)
  wire         q4  = s3[0] ^ k3[0] ^ (a4_r & b_reg[0]);
  wire [W-1:0] x4n = a4_r ? vb     : {W{1'b0}};
  wire [W-1:0] x4q = a4_r ? bm_reg : vm;
  wire [W-1:0] x4  = q4 ? x4q : x4n;
  wire [W-1:0] t4  = s3 ^ k3 ^ x4;
  wire [W-1:0] s4  = {1'b0, t4[W-1:1]};
  wire [W-1:0] k4  = (s3 & k3) | (s3 & x4) | (k3 & x4);

  // q for stage 1 of the next cycle (a_reg shifts by 4 at this edge).
  wire q1_nxt = s4[0] ^ k4[0] ^ (a_reg[4] & b_reg[0]);

  // -------------------------------------------------------------------- adder
  wire [380:0] add_result;
  wire [379:0] c_fb = add_result[379:0];     // C = S + K, issued in FSUM

  // ------------------------------------------------- iteration 0 (C = 0)
  // q0 = a0 & b0, so X0 = a0 ? (b0 ? B+M : B) : 0. B+M comes from the adder.
  // The choice is registered one cycle ahead (BMW) to keep b_reg[0] fanout low.
  (* max_fanout = 40 *) reg x0_b;            // X0 = B
  (* max_fanout = 40 *) reg x0_bm;           // X0 = B+M
  wire [W-1:0] x0     = ({W{x0_b}}  & vb)
                      | ({W{x0_bm}} & add_result[W-1:0]);
  wire [W-1:0] s_init = {1'b0, x0[W-1:1]};
  wire         q1_init = s_init[0] ^ (a_reg[1] & b_reg[0]);  // K = 0

  // Registered adder input selects, decoded from the next state.
  (* max_fanout = 50 *) reg sel_a_b;         // add_in_a = B
  (* max_fanout = 50 *) reg sel_a_s;         // add_in_a = S
  (* max_fanout = 50 *) reg sel_a_c;         // add_in_a = C (adder feedback)
  (* max_fanout = 50 *) reg sel_b_m;         // add_in_b = M
  (* max_fanout = 50 *) reg sel_b_k;         // add_in_b = K
  reg                       add_sub;

  // Registered, replicated load enables for S and K (decoding st directly
  // would put a high-fanout state decoder in front of all 756 registers).
  (* max_fanout = 40 *) reg ld_init;         // next cycle is BMCAP
  (* max_fanout = 40 *) reg ld_loop;         // next cycle is LOOP
  (* max_fanout = 40 *) reg ld_ab;           // this cycle is IDLE: A and B track the inputs

  wire [379:0] add_in_a = ({380{sel_a_b}} & {3'b000, b_reg})
                        | ({380{sel_a_s}} & {2'b00, s_reg})
                        | ({380{sel_a_c}} & c_fb);
  wire [379:0] add_in_b = ({380{sel_b_m}} & {3'b000, in_m})
                        | ({380{sel_b_k}} & {2'b00, k_reg});

  adder u_adder (
    .clk      (clk),
    .subtract (add_sub),
    .in_a     (add_in_a),
    .in_b     (add_in_b),
    .result   (add_result)
  );

  // ------------------------------------------------------------------ control
  reg [3:0] st_nxt;
  always @(*) begin
    st_nxt = st;
    case (st)
      S_IDLE:  if (start) st_nxt = S_SETUP;
      S_SETUP: st_nxt = S_BMW;
      S_BMW:   st_nxt = S_BMCAP;
      S_BMCAP: st_nxt = S_LOOP;
      S_LOOP:  if (cnt == 8'd93) st_nxt = S_FSUM;    // iterations 373..376 now
      S_FSUM:  st_nxt = S_FSW;
      S_FSW:   st_nxt = S_FSUB;
      S_FSUB:  st_nxt = S_FBW;
      S_FBW:   st_nxt = S_FCAP;
      S_FCAP:  st_nxt = S_IDLE;
      default: st_nxt = S_IDLE;
    endcase
  end

  always @(posedge clk) begin
    if (!resetn) begin
      st      <= S_IDLE;
      done    <= 1'b0;
      sel_a_b <= 1'b0;
      sel_a_s <= 1'b0;
      sel_a_c <= 1'b0;
      sel_b_m <= 1'b0;
      sel_b_k <= 1'b0;
      add_sub <= 1'b0;
      ld_init <= 1'b0;
      ld_loop <= 1'b0;
      ld_ab   <= 1'b1;
    end else begin
      st   <= st_nxt;
      done <= (st == S_FCAP);

      sel_a_b <= (st_nxt == S_SETUP);
      sel_a_s <= (st_nxt == S_FSUM);
      sel_a_c <= (st_nxt == S_FSUB);
      sel_b_m <= (st_nxt == S_SETUP) | (st_nxt == S_FSUB);
      sel_b_k <= (st_nxt == S_FSUM);
      add_sub <= (st_nxt == S_FSUB);
      ld_init <= (st_nxt == S_BMCAP);
      ld_loop <= (st_nxt == S_LOOP);
      ld_ab   <= (st_nxt == S_IDLE);
    end
  end

  // ---------------------------------------------------------------- data path
  // No reset here: st guards every use, which keeps the reset net small.
  always @(posedge clk) begin
    if (ld_ab) begin                         // IDLE: track the inputs until start is taken
      a_reg <= in_a;
      b_reg <= in_b;
    end else if (ld_init) begin              // iteration 0 used bit 0
      a_reg <= a_reg >> 1;
    end else if (ld_loop) begin              // four bits per LOOP cycle
      a_reg <= a_reg >> 4;
    end

    if (ld_init) begin                       // iteration 0
      s_reg <= s_init;
      k_reg <= {W{1'b0}};
    end else if (ld_loop) begin              // four iterations per cycle
      s_reg <= s4;
      k_reg <= k4;
    end

    if (st == S_BMW) begin
      x0_b  <= a_reg[0] & ~b_reg[0];
      x0_bm <= a_reg[0] &  b_reg[0];
    end

    case (st)
      S_BMCAP: begin                         // selects for iterations 1..4
        bm_reg  <= add_result[W-1:0];
        cnt     <= 8'd0;
        sel1_b  <=  a_reg[1] & ~q1_init;
        sel1_m  <= ~a_reg[1] &  q1_init;
        sel1_bm <=  a_reg[1] &  q1_init;
        a2_r    <=  a_reg[2];
        a3_r    <=  a_reg[3];
        a4_r    <=  a_reg[4];
      end
      S_LOOP: begin
        cnt     <= cnt + 8'd1;
        sel1_b  <=  a_reg[4] & ~q1_nxt;
        sel1_m  <= ~a_reg[4] &  q1_nxt;
        sel1_bm <=  a_reg[4] &  q1_nxt;
        a2_r    <=  a_reg[5];
        a3_r    <=  a_reg[6];
        a4_r    <=  a_reg[7];
      end
      S_FSUB: result <= c_fb[376:0];         // C (used if C < M)
      S_FCAP: if (!add_result[380]) result <= add_result[376:0]; // no borrow: C>=M
      default: ;
    endcase
  end

  assign busy = (st != S_IDLE);
endmodule
