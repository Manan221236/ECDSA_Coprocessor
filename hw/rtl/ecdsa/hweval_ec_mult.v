`timescale 1ns / 1ps
// Synthesis wrapper for timing / area evaluation of ec_mult (set as top in Design Sources).
// Registers around the core; the result is fed back into P and k so nothing is optimised away,
// and the only output is one bit that depends on all four result coordinates.
module hweval_ec_mult(
    input   clk     ,
    input   resetn  ,
    output  data_ok );

    localparam [376:0] Q  = 377'h01ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;
    localparam [376:0] KR = 377'h00c5e2f3c8bd4a6f76eaac1eeb5440814482f8d517faf2532624e377854a1bbf5646e689d0c1f552322c8dfd08894e0e;   // k*R mod q

    reg  [255:0] k;
    reg  [376:0] px, py, pz, pt;
    reg          start;
    wire [376:0] ox, oy, oz, ot;
    wire         done, busy;

    ec_mult #(.KW(256)) ec_mult_instance (
        .clk    (clk),   .resetn (resetn), .start (start), .in_op (3'd2),
        .in_k   (k),
        .in_px  (px),    .in_py  (py),     .in_pz (pz),   .in_pt (pt),
        .in_ex  (377'd0), .in_ey (377'd0), .in_ez (377'd0), .in_et (377'd0),
        .in_q   (Q),     .in_kr  (KR),
        .out_x  (ox),    .out_y  (oy),     .out_z (oz),   .out_t (ot),
        .done   (done),  .busy   (busy));

    reg [1:0] state;

    always @(posedge(clk)) begin
        if (!resetn) begin
            k  <= 256'h0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef;
            px <= 377'd1; py <= 377'd2; pz <= 377'd3; pt <= 377'd4;
            start <= 1'b0;
            state <= 2'b00;
        end else begin
            start <= 1'b0;
            case (state)
                2'b00: begin start <= 1'b1; state <= 2'b01; end
                2'b01: if (done) state <= 2'b10;
                default: begin
                    // result becomes the new P; scalar is rotated and mixed with the result
                    px <= ox; py <= oy; pz <= oz; pt <= ot;
                    k  <= {k[254:0], k[255] ^ ox[0]};
                    state <= 2'b00;
                end
            endcase
        end
    end

    assign data_ok = (state == 2'b10) & (ox[376] ^ oy[376] ^ oz[376] ^ ot[376]);
endmodule