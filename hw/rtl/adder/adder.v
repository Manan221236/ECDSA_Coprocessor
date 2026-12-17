`timescale 1ns / 1ps
//------------------------------------------------------------------------------
// adder: 2-stage pipelined 380-bit adder/subtractor, split 190 + 190.
// result is valid 2 clock edges after its inputs are presented.
//   subtract = 0 : result = in_a + in_b          (bit 380 = carry)
//   subtract = 1 : result = in_a - in_b          (bit 380 = borrow)
// The data path has no reset: nothing may read result until 2 cycles after its
// inputs were driven with known values.
//------------------------------------------------------------------------------
module adder (
  input  wire         clk,
  input  wire         subtract,
  input  wire [379:0] in_a,
  input  wire [379:0] in_b,
  output wire [380:0] result
);
  wire [379:0] b_inv = in_b ^ {380{subtract}};

  // Stage 1: low half, high-half operands wait
  reg [189:0] low_s1, a_hi_s1, b_hi_s1;
  reg         carry_s1, sub_s1;

  always @(posedge clk) begin
    {carry_s1, low_s1} <= in_a[189:0] + b_inv[189:0] + subtract;
    a_hi_s1            <= in_a[379:190];
    b_hi_s1            <= b_inv[379:190];
    sub_s1             <= subtract;
  end

  // Stage 2: high half
  reg [189:0] low_s2, hi_s2;
  reg         carry_s2, sub_s2;

  always @(posedge clk) begin
    {carry_s2, hi_s2} <= a_hi_s1 + b_hi_s1 + carry_s1;
    low_s2            <= low_s1;
    sub_s2            <= sub_s1;
  end

  assign result = {carry_s2 ^ sub_s2, hi_s2, low_s2};
endmodule
