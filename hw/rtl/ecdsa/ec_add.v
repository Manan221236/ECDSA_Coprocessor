`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// ec_add: BLS12-377 twisted-Edwards point addition, extended coordinates (X,Y,Z,T)
//         R = P + Q   (Algorithm 1 of the project slides; matches HW.EC_addition)
//
// Resources: THREE carry-save `montgomery` multipliers (4 bits/cycle, 94 LOOP cycles), ONE `modadder`.
// All coordinates are in the Montgomery domain (x*R), so no conversion is needed.
//
// Inputs must stay stable from `start` until `done`.
// in_q  = modulus (377-bit prime)       in_kr = (k * 2^377) mod q   (curve constant)
//
// Single operations reuse the existing paths (no extra operand mux). Pulse only when !busy,
// one start at a time; `done` pulses when finished:
//   start_mul : out_t  = in_pz * in_qz * R^-1 mod in_q   (multiplier 1)
//   start_mod : out_ma = in_qy +/- in_qx mod in_q        (mod_sub = 1 : subtract)
// in_q may be any odd modulus for these two.
//
// Schedule (3 multipliers; one multiplication: done 103 cycles after start, 106 core cycles with FSMs):
//   group 1 : Yp-Xp, Yq-Xq, Yp+Xp, Yq+Xq, Z2 = Zp+Zp    (m2 starts C1 = Tp*Tq meanwhile)
//   batch A : m0 A  = (Yp-Xp)(Yq-Xq)   m1 B  = (Yp+Xp)(Yq+Xq)   m2 C1 = Tp*Tq
//   batch B : m0 T' = E*H              m1 D  = Z2*Zq            m2 C  = C1*kR
//             (group 2 : E=B-A, H=B+A, before m0 starts T')
//   batch C : m0 X' = E*F              m1 Y' = G*H              m2 Z' = F*G
//             (group 3 : F=D-C, G=D+C)
//   result  : X'=m0  Y'=m1  Z'=m2  T'=t_r (saved after batch B, since m0 is reused)
// D = 2*Zp*Zq is computed as (Zp+Zp)*Zq, so no add/sub has to wait for D.
// The modadder is fully pipelined (result 5 cycles after start, one start per cycle):
// each group of add/subs is issued back to back (S_MI, one op per cycle) and the
// results are captured in order as `ma_done` pulses (index wi). A group of n ops
// takes n + 6 cycles (was 7n).
//------------------------------------------------------------------------------
module ec_add (
  input  wire         clk,
  input  wire         resetn,
  input  wire         start,                 // 1-cycle pulse, only when !busy
  input  wire         start_mul,             // single multiplication, see above
  input  wire         start_mod,             // single modular add/sub, see above
  input  wire         mod_sub,
  input  wire [376:0] in_px, in_py, in_pz, in_pt,
  input  wire [376:0] in_qx, in_qy, in_qz, in_qt,
  input  wire [376:0] in_q,                  // modulus
  input  wire [376:0] in_kr,                 // k*R mod q
  output wire [376:0] out_x, out_y, out_z, out_t,
  output wire [376:0] out_ma,                // modadder result (single add/sub)
  output reg          done,                  // 1-cycle pulse, outputs valid from then on
  output wire         busy
);
  // ------------------------------------------------------------------ states
  localparam S_IDLE  = 4'd0,
             S_MI    = 4'd1,   // issue modular add/subs back to back (operands chosen by oi)
             S_MW    = 4'd2,   // wait until the last result of the group is captured
             S_STAB  = 4'd3,   // start m0,m1    : A , B  (m2 started C1 on go)
             S_WAB   = 4'd4,   // wait for batch A
             S_STC   = 4'd5,   // start m1,m2    : D , C
             S_STT   = 4'd6,   // start m0       : T' = E*H
             S_WC    = 4'd7,   // wait for batch B, save T'
             S_STXYZ = 4'd8,   // start m0,m1,m2 : X' , Y' , Z'
             S_WF    = 4'd9;   // wait for batch C, then done

  reg [3:0] st;
  reg [3:0] oi;                // index of the next modular add/sub to issue (0..8)
  reg [3:0] wi;                // index of the next modular add/sub result to capture
  reg       single;            // run only one modular add/sub or one multiplication

  // ----------------------------------------------------------- multipliers
  wire [2:0]   m_busy;
  wire [376:0] res0, res1, res2;

  // registered modular add/sub results
  reg [376:0] s1_r, s2_r, b1_r, b2_r;   // Yp-Xp, Yq-Xq, Yp+Xp, Yq+Xq
  reg [376:0] z2_r;                     // Z2 = Zp+Zp
  reg [376:0] e_r, h_r, f_r, g_r;       // E=B-A, H=B+A, F=D-C, G=D+C
  reg [376:0] t_r;                      // T' (or the single multiplication result)

  wire go       = (st == S_IDLE) & start;
  wire go_mul   = (st == S_IDLE) & start_mul;
  wire sel_xyz  = (st == S_STXYZ);

  wire sel_ab   = (st == S_STAB);
  wire sel_c    = (st == S_STC);

  // multiplier operands (all selects come straight from the registered state)
  wire [376:0] m0a = sel_ab  ? s1_r : e_r;
  wire [376:0] m0b = sel_ab  ? s2_r : (sel_xyz ? f_r : h_r);
  wire [376:0] m1a = sel_ab  ? b1_r : (sel_xyz ? g_r : (sel_c ? z2_r : in_pz));
  wire [376:0] m1b = sel_ab  ? b2_r : (sel_xyz ? h_r : in_qz);
  wire [376:0] m2a = sel_c   ? res2  : (sel_xyz ? f_r : in_pt);
  wire [376:0] m2b = sel_c   ? in_kr : (sel_xyz ? g_r : in_qt);

  wire m0_start = sel_ab | (st == S_STT) | sel_xyz;
  wire m1_start = sel_ab | sel_c | sel_xyz | go_mul;
  wire m2_start = go | sel_c | sel_xyz;

  montgomery u_m0 (.clk(clk), .resetn(resetn), .start(m0_start), .in_a(m0a), .in_b(m0b),
                      .in_m(in_q), .result(res0), .done(), .busy(m_busy[0]));
  montgomery u_m1 (.clk(clk), .resetn(resetn), .start(m1_start), .in_a(m1a), .in_b(m1b),
                      .in_m(in_q), .result(res1), .done(), .busy(m_busy[1]));
  montgomery u_m2 (.clk(clk), .resetn(resetn), .start(m2_start), .in_a(m2a), .in_b(m2b),
                      .in_m(in_q), .result(res2), .done(), .busy(m_busy[2]));

  // ------------------------------------------------------- modular add/sub
  reg  [376:0] ma_a_r, ma_b_r;
  reg          ma_sub_r, ma_start_r;
  wire [376:0] ma_res;
  wire         ma_done;

  modadder u_madd (
    .in_a     (ma_a_r),
    .in_b     (ma_b_r),
    .in_m     (in_q),
    .subtract (ma_sub_r),
    .start    (ma_start_r),
    .clk      (clk),
    .resetn   (resetn),
    .result   (ma_res),
    .done     (ma_done)
  );

  // operands of modular op `oi`
  reg [376:0] op_a, op_b;
  reg         op_sub;
  always @(*) begin
    op_a = in_py; op_b = in_px; op_sub = 1'b1;           // oi = 0 : s1 = Yp - Xp
    case (oi)
      4'd1: begin op_a = in_qy; op_b = in_qx; op_sub = 1'b1; end   // s2 = Yq - Xq
      4'd2: begin op_a = in_py; op_b = in_px; op_sub = 1'b0; end   // b1 = Yp + Xp
      4'd3: begin op_a = in_qy; op_b = in_qx; op_sub = 1'b0; end   // b2 = Yq + Xq
      4'd4: begin op_a = in_pz; op_b = in_pz; op_sub = 1'b0; end   // Z2 = Zp + Zp
      4'd5: begin op_a = res1;  op_b = res0;  op_sub = 1'b1; end   // E  = B - A
      4'd6: begin op_a = res1;  op_b = res0;  op_sub = 1'b0; end   // H  = B + A
      4'd7: begin op_a = res1;  op_b = res2;  op_sub = 1'b1; end   // F  = D - C
      4'd8: begin op_a = res1;  op_b = res2;  op_sub = 1'b0; end   // G  = D + C
      default: ;
    endcase
  end

  // ----------------------------------------------------------------- control
  wire mults_idle = (m_busy == 3'b000);

  // last op of each group (issue side and capture side use the same numbers)
  wire oi_last = single | (oi == 4'd4) | (oi == 4'd6) | (oi == 4'd8);
  wire wi_last = single | (wi == 4'd4) | (wi == 4'd6) | (wi == 4'd8);

  always @(posedge clk) begin
    if (!resetn) begin
      st         <= S_IDLE;
      oi         <= 4'd0;
      wi         <= 4'd0;
      single     <= 1'b0;
      done       <= 1'b0;
      ma_start_r <= 1'b0;
      ma_sub_r   <= 1'b0;
    end else begin
      done       <= 1'b0;
      ma_start_r <= (st == S_MI);                 // start pulse aligned with its operands

      // capture modadder results in issue order, whatever the state
      if (ma_done) begin
        case (wi)
          4'd0: s1_r <= ma_res;
          4'd1: s2_r <= ma_res;
          4'd2: b1_r <= ma_res;
          4'd3: b2_r <= ma_res;
          4'd4: z2_r <= ma_res;
          4'd5: e_r  <= ma_res;
          4'd6: h_r  <= ma_res;
          4'd7: f_r  <= ma_res;
          4'd8: g_r  <= ma_res;
          default: ;
        endcase
        wi <= wi + 4'd1;
      end

      case (st)
        S_IDLE: if (start) begin
          oi <= 4'd0;
          wi <= 4'd0;
          st <= S_MI;                             // m2 starts C1 now (go)
        end else if (start_mul) begin
          single <= 1'b1;
          st     <= S_WF;                         // m1 starts now (go_mul)
        end else if (start_mod) begin
          oi     <= mod_sub ? 4'd1 : 4'd3;        // Yq-Xq or Yq+Xq
          wi     <= mod_sub ? 4'd1 : 4'd3;
          single <= 1'b1;
          st     <= S_MI;
        end

        S_MI: begin                               // one op per cycle
          ma_a_r   <= op_a;
          ma_b_r   <= op_b;
          ma_sub_r <= op_sub;
          oi       <= oi + 4'd1;
          if (oi_last) st <= S_MW;
        end

        S_MW: if (ma_done & wi_last) begin        // last result of the group
          if (single) begin
            single <= 1'b0;
            done   <= 1'b1;
            st     <= S_IDLE;
          end else begin
            case (wi)
              4'd4:    st <= S_STAB;
              4'd6:    st <= S_STT;
              default: st <= S_STXYZ;             // wi == 8
            endcase
          end
        end

        S_STAB:  st <= S_WAB;                     // m0,m1 start A,B this cycle
        S_WAB:   if (mults_idle) st <= S_STC;     // A,B,C1 are done
        S_STC:   st <= S_MI;                      // D,C start this cycle; oi == 5 (E, H)
        S_STT:   st <= S_WC;                      // T' = E*H starts this cycle
        S_WC:    if (mults_idle) begin            // T',D,C are done; oi == 7 (F, G)
          t_r <= res0;
          st  <= S_MI;
        end
        S_STXYZ: st <= S_WF;
        S_WF:    if (mults_idle) begin
          if (single) t_r <= res1;                // single multiplication result
          single <= 1'b0;
          done   <= 1'b1;
          st     <= S_IDLE;
        end

        default: st <= S_IDLE;
      endcase
    end
  end

  assign busy  = (st != S_IDLE);
  assign out_x = res0;
  assign out_y = res1;
  assign out_z = res2;
  assign out_t = t_r;
  assign out_ma = ma_res;
endmodule