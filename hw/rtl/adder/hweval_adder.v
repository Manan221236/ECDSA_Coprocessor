`timescale 1ns / 1ps
// Area and timing evaluation of the 2-stage pipelined adder.
// The adder has no start/done: result is valid 2 clock edges after the inputs
// change. The FSM loads new inputs, waits 2 cycles, then feeds the result back
// as the next inputs, so synthesis cannot treat any operand as a constant.
module hweval_adder (
    input   clk     ,
    input   resetn  ,
    output  data_ok );

    reg          subtract;
    reg  [379:0] in_a;
    reg  [379:0] in_b;
    wire [380:0] result;

    adder dut (
        .clk      (clk     ),
        .subtract (subtract),
        .in_a     (in_a    ),
        .in_b     (in_b    ),
        .result   (result  ));

    localparam [1:0] S_FEED = 2'd0,   // result valid: load next inputs
                     S_W1   = 2'd1,   // stage 1 is capturing
                     S_W2   = 2'd2;   // stage 2 is capturing

    reg [1:0] state;

    always @(posedge clk) begin
        if (!resetn) begin
            in_a     <= 380'b1;
            in_b     <= 380'b1;
            subtract <= 1'b0;
            state    <= S_W1;          // give the pipeline 2 cycles before the first read
        end else begin
            case (state)
              S_FEED: begin
                  in_a     <= in_b ^ result[379:0];
                  in_b     <= result[379:0];
                  subtract <= result[380] & result[379];
                  state    <= S_W1;
              end
              S_W1:    state <= S_W2;
              default: state <= S_FEED;
            endcase
        end
    end

    assign data_ok = (state == S_FEED) & result[380] & result[379];

endmodule
