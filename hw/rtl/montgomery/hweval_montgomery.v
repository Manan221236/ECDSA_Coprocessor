`timescale 1ns / 1ps
// Area and timing evaluation of N montgomery multipliers sharing one modulus.
// The modulus register rotates between runs. If it never changed, synthesis could
// treat it as a constant and report an unrealistically small and fast design.
module hweval_montgomery #(parameter integer N = 3) (
    input   clk     ,
    input   resetn  ,
    output  data_ok );

    reg  [N*377-1:0] in_a, in_b;
    reg  [376:0]     in_m;
    reg              start;
    wire [N*377-1:0] result;
    wire [N-1:0]     done, busy;

    genvar i;
    generate
      for (i = 0; i < N; i = i + 1) begin : g_mul
        montgomery u_mul (.clk    (clk               ),
                             .resetn (resetn            ),
                             .start  (start             ),
                             .in_a   (in_a[i*377 +: 377]),
                             .in_b   (in_b[i*377 +: 377]),
                             .in_m   (in_m              ),
                             .result (result[i*377 +: 377]),
                             .done   (done[i]           ),
                             .busy   (busy[i]           ));
      end
    endgenerate

    reg [1:0] state;

    always @(posedge clk) begin
        if (!resetn) begin
            in_a  <= {N*377{1'b1}};
            in_b  <= {N*377{1'b1}};
            in_m  <= 377'h1ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;
            start <= 1'b0;
            state <= 2'b00;
        end else begin
            start <= 1'b0;
            case (state)
              2'b00: begin
                  start <= 1'b1;
                  state <= 2'b01;
              end
              2'b01: if (start == 1'b0 && busy == {N{1'b0}}) state <= 2'b10;
              default: begin
                  in_a  <= in_b ^ result;
                  in_b  <= result;
                  in_m  <= {in_m[375:0], in_m[376]};
                  state <= 2'b00;
              end
            endcase
        end
    end

    // depends on every result bit, so nothing is optimized away
    assign data_ok = (state == 2'b10) & (^result);

endmodule
