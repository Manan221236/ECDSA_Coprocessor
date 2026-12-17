`timescale 1ns / 1ps

`define RESET_TIME 25
`define CLK_PERIOD 10
`define CLK_HALF 5

module tb_montgomery();

    // Define internal regs and wires
    reg          clk;
    reg          resetn;
    reg  [376:0] in_a;
    reg  [376:0] in_b;
    reg  [376:0] in_m;
    reg          start;
    wire [376:0] result;
    wire         done;
    wire         busy;

    reg  [376:0] expected;
    reg          result_ok;

    // Instantiating montgomery
    montgomery dut (
        .clk    (clk    ),
        .resetn (resetn ),
        .start  (start  ),
        .in_a   (in_a   ),
        .in_b   (in_b   ),
        .in_m   (in_m   ),
        .result (result ),
        .done   (done   ),
        .busy   (busy   ));

    // Generate Clock
    initial begin
        clk = 0;
        forever #`CLK_HALF clk = ~clk;
    end

    // Initialize signals to zero
    initial begin
        in_a  <= 0;
        in_b  <= 0;
        in_m  <= 0;
        start <= 0;
    end

    // Reset the circuit
    initial begin
        resetn = 0;
        #`RESET_TIME
        resetn = 1;
    end

    // done is a 1-cycle pulse, result stays valid afterwards
    task perform_mul;
        input [376:0] a;
        input [376:0] b;
        input [376:0] m;
        begin
            in_a  <= a;
            in_b  <= b;
            in_m  <= m;
            start <= 1'd1;
            #`CLK_PERIOD;
            start <= 1'd0;
            wait (done==1);
            #`CLK_PERIOD;
        end
    endtask

    initial begin

    #`RESET_TIME

    $display("\nMontgomery multiplication with testvector 1");

    // python testvectors.py multiplication 2026 (official vector)
    #`CLK_PERIOD;
    perform_mul(377'h04720ec535c2b907cf6ae8fe8641f3a8198151301468620cd17bc69812efa0841f731bd68fb250cb6bc3c0c7361cc60,
                377'h16a80c5c63b1654b311f9a4f0855d7dc4e4e7a7b9cab28eb1b5d83f97227bb0f09ca9e07aac096a397b90ae2e733f51,
                377'h1b74337881dd202c86f86acec471e0a24985ac7cd5dd52f929730e8cdd725df7d00d11d1be6e8479040dc68f9059177);
    expected  = 377'h11a07e0b1b13a39d571209998e9a97666a3add572ca862cd0d34f7b413afc3d279aa64781efe47a2db68455f212a786;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);
    #`CLK_PERIOD;


    $display("\nMontgomery multiplication with testvector 2");

    // python testvectors.py multiplication 1
    perform_mul(377'h01b8a55b0f9f0ec9a380d9663d7e16cd96fe122a8b4f1e212c00772de94d88c20060be12d6c3abb0a05600685e8916a,
                377'h0d07020c5b8695ee00b13b98bfb7aa172c5f3f5702915d66a6ab12f5f5fb7048142eb8c8837de3d99f8364b9bbd7275,
                377'h108fdf501b93e63e66c6e844aed030c61606436db4ffcbb6eec116e1df61006ae2ab0260b537e7c7a65f0407a6e75f5);
    expected  = 377'h05752257d8d92ab267903ab686f246ef68c9e433d3ec09cfb625deb2c101d25f04b770b72b0e9c66ee79cf720168b8a;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);
    #`CLK_PERIOD;


    $display("\nMontgomery multiplication with testvector 3");

    // python testvectors.py multiplication 2
    perform_mul(377'h12225959377f1ba914e1339a824d28fcb6a79f152a83cd5330ac236a6d8a592c3de20bc5d99cabb52e3f66df09a8ba9,
                377'h1a18a38ca5b2a1449dac9000db71fd4a5709e7c893c06f4dfc55f452df01ff7034721ec7b7ad1b81a9fcbb8fa9d363b,
                377'h1c4ed50cdfcd2a40f8b3c863a3aab61ff227d6daa1bd7f1c606f42f536f6053f2e95251a315d2f0ee18f9b78e4bdc5f);
    expected  = 377'h013bc141e6e56a9597108c1f9cf5e6b33398c0fbc5830999113873ea13aaf9570946ad13136f5905c6383e1c672202e;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);
    #`CLK_PERIOD;

    $finish;

    end

endmodule
