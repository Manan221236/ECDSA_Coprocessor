`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// ec_mult: scalar multiplication  R = k * P   (left-to-right double-and-add)
//
// Same algorithm as HW.EC_scalar_mult / SW.EC_scalar_mult, so the result is
// bit-identical to the golden model (same projective representative):
//     R = (0,1,1,0)
//     for each bit of k, starting at the leading 1:
//         R = R + R ;  if (bit) R = R + P
//
// Reuses the ec_add block (3 carry-save Montgomery multipliers + one modadder), so
// there is no extra multiplier hardware: ec_mult only adds a small FSM, the
// accumulator R (4 x 377 FF) and a Q-operand mux (R or P) in front of ec_add.
//
// Inputs in_k, in_p*, in_q, in_kr must stay stable from `start` until `done`
// (the interface registers hold them anyway).  Points are in the Montgomery
// domain (x*R), exactly as for ec_add.
//
// in_op selects what one `start` does (all share the ec_add datapath):
//   OP_MONT   : out_t = in_ez * in_pz * R^-1 mod in_q
//   OP_ECADD  : (out_x,y,z,t) = E + P
//   OP_ECMUL  : (out_x,y,z,t) = in_k * P       (described above)
//   OP_MODADD : out_t = in_py + in_px mod in_q
//   OP_MODSUB : out_t = in_py - in_px mod in_q
//
// Cycles: (#doublings + #additions) * (ec_add cycles + 3)
//         = (h + popcount(k)) * (ec_add cycles + 3), h = bit length of k
//------------------------------------------------------------------------------
module ec_mult #(
  parameter KW = 256                                // scalar width in bits
)(
  input  wire          clk,
  input  wire          resetn,
  input  wire          start,                       // 1-cycle pulse, only when !busy
  input  wire [2:0]    in_op,                       // operation, see above
  input  wire [KW-1:0] in_k,                        // scalar
  input  wire [376:0]  in_px, in_py, in_pz, in_pt,  // point P (extended, Montgomery domain)
  input  wire [376:0]  in_ex, in_ey, in_ez, in_et,  // point E (only OP_ECADD, OP_MONT)
  input  wire [376:0]  in_q,                        // modulus
  input  wire [376:0]  in_kr,                       // k_curve * R mod q (curve constant)
  output wire [376:0]  out_x, out_y, out_z, out_t,  // R = k * P
  output reg           done,                        // 1-cycle pulse, outputs valid from then on
  output wire          busy
);
  localparam IW = (KW <= 2) ? 1 : $clog2(KW);

  localparam [2:0] OP_MONT   = 3'd0,
                   OP_ECADD  = 3'd1,
                   OP_ECMUL  = 3'd2,
                   OP_MODADD = 3'd3,
                   OP_MODSUB = 3'd4;

  wire is_ecmul = (in_op == OP_ECMUL);
  wire is_ecadd = (in_op == OP_ECADD);
  wire is_mont  = (in_op == OP_MONT);
  wire is_mod   = (in_op == OP_MODADD) | (in_op == OP_MODSUB);

  // ------------------------------------------------------------------ states
  localparam S_IDLE  = 3'd0,
             S_BIT   = 3'd1,   // register the current scalar bit
             S_DEC   = 3'd2,   // skip leading zeros, or begin the doubling
             S_ASTRT = 3'd3,   // pulse ec_add.start
             S_AWAIT = 3'd4,   // wait for ec_add, capture R
             S_NEXT  = 3'd5;   // next bit or finish

  reg [2:0]    st;
  reg [IW-1:0] idx;            // index of the current bit
  reg          bit_r;          // k[idx], registered
  reg          started;        // leading 1 already seen
  reg          addph;          // 0 : doubling (Q = R)   1 : addition (Q = P)

  // ------------------------------------------------------------ accumulator R
  reg [376:0] r_x, r_y, r_z, r_t;

  // ---------------------------------------------------------------- ec_add
  wire [376:0] a_x, a_y, a_z, a_t, a_ma;
  wire         a_done, a_busy;
  wire         a_start     = (st == S_ASTRT) & (is_ecmul | is_ecadd);
  wire         a_start_mul = (st == S_ASTRT) & is_mont;
  wire         a_start_mod = (st == S_ASTRT) & is_mod;

  wire [376:0] q_x = addph ? in_px : r_x;
  wire [376:0] q_y = addph ? in_py : r_y;
  wire [376:0] q_z = addph ? in_pz : r_z;
  wire [376:0] q_t = addph ? in_pt : r_t;

  ec_add u_add (
    .clk    (clk),   .resetn (resetn), .start (a_start),
    .start_mul (a_start_mul), .start_mod (a_start_mod), .mod_sub (in_op == OP_MODSUB),
    .in_px  (r_x),   .in_py  (r_y),    .in_pz (r_z),   .in_pt (r_t),
    .in_qx  (q_x),   .in_qy  (q_y),    .in_qz (q_z),   .in_qt (q_t),
    .in_q   (in_q),  .in_kr  (in_kr),
    .out_x  (a_x),   .out_y  (a_y),    .out_z (a_z),   .out_t (a_t),
    .out_ma (a_ma),
    .done   (a_done),.busy   (a_busy));

  // ----------------------------------------------------------------- control
  always @(posedge clk) begin
    if (!resetn) begin
      st      <= S_IDLE;
      done    <= 1'b0;
      idx     <= {IW{1'b0}};
      bit_r   <= 1'b0;
      started <= 1'b0;
      addph   <= 1'b0;
      r_x     <= 377'd0;
      r_y     <= 377'd1;
      r_z     <= 377'd1;
      r_t     <= 377'd0;
    end else begin
      done <= 1'b0;

      case (st)
        S_IDLE: if (start) begin
          idx     <= is_ecmul ? (KW - 1) : {IW{1'b0}};
          started <= 1'b0;
          addph   <= ~is_ecmul;    // single ops take their Q operand from P
          r_x     <= is_ecadd ? in_ex : 377'd0;          // OP_ECMUL: R = O = (0,1,1,0)
          r_y     <= is_ecadd ? in_ey : 377'd1;
          r_z     <= is_ecmul ? 377'd1 : in_ez;
          r_t     <= is_ecadd ? in_et : 377'd0;
          st      <= is_ecmul ? S_BIT : S_ASTRT;
        end

        S_BIT: begin
          bit_r <= in_k[idx];
          st    <= S_DEC;
        end

        S_DEC: begin
          if (!started && !bit_r) begin
            st <= S_NEXT;          // leading zero: nothing to do
          end else begin
            started <= 1'b1;
            addph   <= 1'b0;       // doubling first
            st      <= S_ASTRT;
          end
        end

        S_ASTRT: st <= S_AWAIT;    // one ec_add start is high this cycle

        S_AWAIT: if (a_done) begin
          r_x <= a_x; r_y <= a_y; r_z <= a_z;
          r_t <= is_mod ? a_ma : a_t;
          if (!addph && bit_r) begin
            addph <= 1'b1;         // now R = R + P
            st    <= S_ASTRT;
          end else begin
            st    <= S_NEXT;
          end
        end

        S_NEXT: begin
          if (idx == {IW{1'b0}}) begin
            done <= 1'b1;
            st   <= S_IDLE;
          end else begin
            idx <= idx - 1'b1;
            st  <= S_BIT;
          end
        end

        default: st <= S_IDLE;
      endcase
    end
  end

  assign busy  = (st != S_IDLE);
  assign out_x = r_x;
  assign out_y = r_y;
  assign out_z = r_z;
  assign out_t = r_t;
endmodule