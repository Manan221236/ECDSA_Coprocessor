`timescale 1ns / 1ps

`define RESET_TIME 25
`define CLK_PERIOD 10
`define CLK_HALF 5

// The adder is a 2-stage pipeline without start/done:
// the result is ready 2 clock edges after the inputs are applied.
module tb_adder();

    // Define internal regs and wires
    reg          clk;
    reg  [379:0] in_a;
    reg  [379:0] in_b;
    reg          subtract;
    wire [380:0] result;

    reg  [380:0] expected;
    reg          result_ok;

    // Instantiating adder
    adder dut (
        .clk      (clk     ),
        .subtract (subtract),
        .in_a     (in_a    ),
        .in_b     (in_b    ),
        .result   (result  ));

    // Generate Clock
    initial begin
        clk = 0;
        forever #`CLK_HALF clk = ~clk;
    end

    // Initialize signals to zero
    initial begin
        in_a     <= 0;
        in_b     <= 0;
        subtract <= 0;
    end

    // Apply inputs and wait 3 clock periods (at least 2 clock edges)
    task perform_add;
        input [379:0] a;
        input [379:0] b;
        begin
            in_a     <= a;
            in_b     <= b;
            subtract <= 1'd0;
            #(3*`CLK_PERIOD);
        end
    endtask

    task perform_sub;
        input [379:0] a;
        input [379:0] b;
        begin
            in_a     <= a;
            in_b     <= b;
            subtract <= 1'd1;
            #(3*`CLK_PERIOD);
        end
    endtask

    initial begin

    #`RESET_TIME

    /*************TEST ADDITION*************/

    $display("\nAddition with testvector 1");

    // python testvectors.py adder 2026
    perform_add(380'hdba19bd881dd202c86f86acec471e0a24985ac7cd5dd52f929730e8cdd725df7d00d11d1be6e8479040dc68f9059177,
                380'hff3211adb79fd934566353cd4ab3d44a6306fdacea45b505faeed524f061fe7bef802da84e20d5446fd18756c675dd7);
    expected  = 381'h1dad3ad86397cf960dd5bbe9c0f25b4ecac8caa29c02307ff2461e3b1cdd45c73bf8d3f7a0c8f59bd73df4de656cef4e;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nAddition with testvector 2");

    // Check if 1+1=2
    perform_add(380'h1,
                380'h1);
    expected  = 381'h2;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nAddition with testvector 3");

    // python testvectors.py adder 1
    perform_add(380'h847efa901b93e63e66c6e844aed030c61606436db4ffcbb6eec116e1df61006ae2ab0260b537e7c7a65f0407a6e75f5,
                380'h9244252b2b32f5080a47c1aaec4e4793ad045598404ee9d81ac18e0fc8ae892ce30bc0738bfb937846b50470057075f);
    expected  = 381'h116c31fbb46c6db46710ea9ef9b1e7859c30a9905f54eb58f0982a4f1a80f8997c5b6c2d441337b3fed140877ac57d54;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nAddition with testvector 4");

    // python testvectors.py adder 2
    perform_add(380'he276a81cdfcd2a40f8b3c863a3aab61ff227d6daa1bd7f1c606f42f536f6053f2e95251a315d2f0ee18f9b78e4bdc5f,
                380'h9112caf9377f1ba914e1339a824d28fcb6a79f152a83cd5330ac236a6d8a592c3de20bc5d99cabb52e3f66df09a8ba9);
    expected  = 381'h173897316174c45ea0d94fbfe25f7df1ca8cf75efcc414c6f911b665fa4805e6b6c7730e00af9dac40fcf0257ee66808;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);

    /*************TEST SUBTRACTION*************/

    $display("\nSubtraction with testvector 1");

    // python testvectors.py subtractor 2026 (A < B, so bit 380 = borrow = 1)
    perform_sub(380'hdba19bd881dd202c86f86acec471e0a24985ac7cd5dd52f929730e8cdd725df7d00d11d1be6e8479040dc68f9059177,
                380'hff3211adb79fd934566353cd4ab3d44a6306fdacea45b505faeed524f061fe7bef802da84e20d5446fd18756c675dd7);
    expected  = 381'h1dc6f8a2aca3d46f83095170179be0c57e67eaecfeb979df32e843967ed105f7be08ce429704daf34943c3f38c9e33a0;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nSubtraction with testvector 2");

    // Check if 1-1=0
    perform_sub(380'h1,
                380'h1);
    expected  = 381'h0;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nSubtraction with testvector 3");

    // python testvectors.py subtractor 1 (A < B, so bit 380 = borrow = 1)
    perform_sub(380'h847efa901b93e63e66c6e844aed030c61606436db4ffcbb6eec116e1df61006ae2ab0260b537e7c7a65f0407a6e75f5,
                380'h9244252b2b32f5080a47c1aaec4e4793ad045598404ee9d81ac18e0fc8ae892ce30bc0738bfb937846b50470057075f);
    expected  = 381'h1f23ad564f060f1365c7f2699c281e9326901edd574b0e1ded3ff88d216b2773dff9f41ed293c544f5fa9ff97a176e96;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);


    $display("\nSubtraction with testvector 4");

    // python testvectors.py subtractor 2
    perform_sub(380'he276a81cdfcd2a40f8b3c863a3aab61ff227d6daa1bd7f1c606f42f536f6053f2e95251a315d2f0ee18f9b78e4bdc5f,
                380'h9112caf9377f1ba914e1339a824d28fcb6a79f152a83cd5330ac236a6d8a592c3de20bc5d99cabb52e3f66df09a8ba9);
    expected  = 381'h5163dd23a84e0e97e3d294c9215d8d233b8037c57739b1c92fc31f8ac96bac12f0b3195457c08359b3503499db150b6;
    result_ok = (expected==result);
    $display("result calculated=%x", result);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-result);

    $finish;

    end

endmodule
