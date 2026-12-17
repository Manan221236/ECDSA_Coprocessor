`timescale 1ns / 1ps
// Synthesis wrapper for timing / area evaluation of ec_add (set as top in Design Sources).
// Registers around the core, results are fed back so nothing is optimised away,
// and the only output is one bit that depends on all four result coordinates.
module hweval_ec_add(
    input   clk     ,
    input   resetn  ,
    output  data_ok );

    localparam [376:0] Q  = 377'h01ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;
    localparam [376:0] KR = 377'h00c5e2f3c8bd4a6f76eaac1eeb5440814482f8d517faf2532624e377854a1bbf5646e689d0c1f552322c8dfd08894e0e;   // k*R mod q

    reg  [376:0] px, py, pz, pt, qx, qy, qz, qt;
    reg          start;
    wire [376:0] ox, oy, oz, ot;
    wire         done, busy;

    ec_add ec_add_instance (
        .clk    (clk),   .resetn (resetn), .start (start),
        .start_mul (1'b0), .start_mod (1'b0), .mod_sub (1'b0),
        .in_px  (px),    .in_py  (py),     .in_pz (pz),   .in_pt (pt),
        .in_qx  (qx),    .in_qy  (qy),     .in_qz (qz),   .in_qt (qt),
        .in_q   (Q),     .in_kr  (KR),
        .out_x  (ox),    .out_y  (oy),     .out_z (oz),   .out_t (ot), .out_ma (),
        .done   (done),  .busy   (busy));

    reg [1:0] state;

    always @(posedge(clk)) begin
        if (!resetn) begin
            px <= 377'd1; py <= 377'd2; pz <= 377'd3; pt <= 377'd4;
            qx <= 377'd5; qy <= 377'd6; qz <= 377'd7; qt <= 377'd8;
            start <= 1'b0;
            state <= 2'b00;
        end else begin
            start <= 1'b0;
            case (state)
                2'b00: begin start <= 1'b1; state <= 2'b01; end
                2'b01: if (done) state <= 2'b10;
                default: begin
                    // result becomes the new P, old P becomes the new Q (all values stay < q)
                    px <= ox; py <= oy; pz <= oz; pt <= ot;
                    qx <= px; qy <= py; qz <= pz; qt <= pt;
                    state <= 2'b00;
                end
            endcase
        end
    end

    assign data_ok = (state == 2'b10) & (ox[376] ^ oy[376] ^ oz[376] ^ ot[376]);
endmodule