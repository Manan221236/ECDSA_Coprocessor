`timescale 1ns / 1ps

`define RESET_TIME 25
`define CLK_PERIOD 10
`define CLK_HALF 5

// Each 253-bit scalar multiplication takes about 130k cycles, use "run all".
module tb_ec_mult();

    // BLS12-377 modulus q and the curve constant k*R mod q
    localparam [376:0] Q  = 377'h1ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;
    localparam [376:0] KR = 377'h0c5e2f3c8bd4a6f76eaac1eeb5440814482f8d517faf2532624e377854a1bbf5646e689d0c1f552322c8dfd08894e0e;
    localparam [2:0]   OP_ECMUL = 3'd2;

    // Define internal regs and wires
    reg          clk;
    reg          resetn;
    reg          start;
    reg  [255:0] in_s;
    reg  [376:0] in_x, in_y, in_z, in_t;
    wire [376:0] out_x, out_y, out_z, out_t;
    wire         done;
    wire         busy;

    reg  [376:0] exp_x, exp_y, exp_z, exp_t;
    reg          result_ok;

    // Instantiating ec_mult in scalar multiplication mode
    ec_mult #(.KW(256)) dut (
        .clk    (clk     ),
        .resetn (resetn  ),
        .start  (start   ),
        .in_op  (OP_ECMUL),
        .in_k   (in_s    ),
        .in_px  (in_x    ), .in_py (in_y), .in_pz (in_z), .in_pt (in_t),
        .in_ex  (377'd0  ), .in_ey (377'd0), .in_ez (377'd0), .in_et (377'd0),
        .in_q   (Q       ),
        .in_kr  (KR      ),
        .out_x  (out_x   ), .out_y (out_y), .out_z (out_z), .out_t (out_t),
        .done   (done    ),
        .busy   (busy    ));

    // Generate Clock
    initial begin
        clk = 0;
        forever #`CLK_HALF clk = ~clk;
    end

    // Initialize signals to zero
    initial begin
        start <= 0;
        in_s  <= 0;
        in_x  <= 0; in_y <= 0; in_z <= 0; in_t <= 0;
    end

    // Reset the circuit
    initial begin
        resetn = 0;
        #`RESET_TIME
        resetn = 1;
    end

    task perform_ec_mult;
        input [252:0] s;
        input [376:0] x, y, z, t;
        begin
            in_s  <= {3'b0, s};
            in_x  <= x; in_y <= y; in_z <= z; in_t <= t;
            start <= 1'd1;
            #`CLK_PERIOD;
            start <= 1'd0;
            wait (done==1);
            #`CLK_PERIOD;
        end
    endtask

    task show_result;
        begin
            result_ok = (out_x==exp_x) && (out_y==exp_y) && (out_z==exp_z) && (out_t==exp_t);
            $display("X calculated=%x", out_x);
            $display("X expected  =%x", exp_x);
            $display("Y calculated=%x", out_y);
            $display("Y expected  =%x", exp_y);
            $display("Z calculated=%x", out_z);
            $display("Z expected  =%x", exp_z);
            $display("T calculated=%x", out_t);
            $display("T expected  =%x", exp_t);
            $display("result_ok   =%b", result_ok);
        end
    endtask

    initial begin

    #`RESET_TIME

    $display("\nEC scalar multiplication with testvector 1");

    // python testvectors.py EC_mult 2026
    #`CLK_PERIOD;
    perform_ec_mult(253'h09441aceeab567fde648cb57102fadd65d98c0acb81dd201be5e06acec471e09,
                    377'h0b6dde346383f98e55a5461a7da76dfa61c560644480a1ffb9762025bef092a02a7189db0a59e77ad40a59abbf403b0,
                    377'h0680908be301195eb68ade4a3b9181a93c7d105d7692b0baeca2c39bb3606afc574ff5d1456d95c8aa567f718849db6,
                    377'h17831172e2de658135788c471ad164fdac4e3b5dc3790bcb7b1455c0ac5bf9124e0431e73c62fe6a33b03d6baa402ea,
                    377'h019f3a082cfd4b92fbaf55bece6b8b2736ce7de67d32e065fc2a803a76583cedbe69a51e768951152498d25f2a47867);
    exp_x = 377'h160cd9ee4afb04791e498de2f405f778536812f1c5ffb2d521349b2877e852defbdd9ae43ab8325dd445689417d7aec;
    exp_y = 377'h1273c796b9151c26028ecbd620f6a57ac5d6bd60039d61ae165890618d6b1e034530aa932e699ee81e9a8e5cca6ea97;
    exp_z = 377'h01a142dc177afe119ff68ef6240f6943d8fd91fcb609151895abd66eafb3b0b22ea144a391fdb1a78363d18bb4bbe63;
    exp_t = 377'h0a3280b15ccdb215c8991a0effb66d9775f34e7762a47888dcdb831885ced49c53a59b48c7e5d1bdd08695f02b4b9e4;
    show_result;
    #`CLK_PERIOD;


    $display("\nEC scalar multiplication with testvector 2");

    // python testvectors.py EC_mult 1
    #`CLK_PERIOD;
    perform_ec_mult(253'h0a37a6619e9313e123b70328a41f575daf537e2631b93e62dc5aee844aed030b,
                    377'h183315f7500db7442908eae461aa5fa3470bfe0a361fb51e3fe01491cc625e3e938c5efa2baa3621af67b122bec30fa,
                    377'h10868846e32c6281af712d24e51525879035dfea121304322b0b082691ee1be10a5750b804f0b1ce1f5278bda358f59,
                    377'h07b85e01b2b30f84b0ad26d13a37b84bbd4a0caaf0e90553668f0a82ae538b1654a516295c257ff82647fe7e3d2415b,
                    377'h1615bd957eb8772b1bce2f3e10f092ad7ecfefb0990060cad5b970905cb6ee7f731de19a06711be9237cdf8a1b82ea1);
    exp_x = 377'h0448351f3a86ff267053258af5d36356423f87da7d47cec6c44a6c4d4dfde657c81c57f3c2ed1d9a7115d3dd051a497;
    exp_y = 377'h11767ef5ae9e5e44a77e11cac4edf950523811a568e571923b79b56f50f92fcac991c8f9b07eb2475711bc721791638;
    exp_z = 377'h00d5042d0b7bdde55d02f6122b4161da5641600026e19439e897df21e109a3fbfbd367082f467eb4f7c25d52d2510c8;
    exp_t = 377'h08cc3a4059eb57b2721814c52b18236ecf3c7becdf50ec8ae1d70cfb76ddd00ce07832b01f29f30dd4a1dab5f373650;
    show_result;
    #`CLK_PERIOD;


    $display("\nEC scalar multiplication with testvector 3");

    // python testvectors.py EC_mult 2
    perform_ec_mult(253'h09927cacc36d2564f22fa94f9462dba86b42d930fdfcd2a30579bc863a3aab60,
                    377'h01e98c6db4a37ae4130d34ba5f55c64639ba19c64aa1598e5b50698d30d7d36befd5a47ca520bd0e76389a1a043f651,
                    377'h11d801a573f78c7304537d5d9002605bd457307c0101c8636488ba5f74092551490d1e6ab96d999f9013c06cb7dce8e,
                    377'h0529858d2969c678089300ec66aab6e9bd077b1f4dd293e29a9b5d45ae3f609b0e6b4c9083e5e91952ffbbb7ad9e1d8,
                    377'h0e19125187fc9e5c16051547f8c460cb259f4d9142ba606e1087fd73b9c0803270c280a89912b48fa2f280e36e85209);
    exp_x = 377'h0cb94bdd1e7eaa176d6cb3699dc41550b267c37a8bc9aefd5a05c84d7789fe283e58860ce6c89401d7802e1b2e675ae;
    exp_y = 377'h1470706a88ad79fcec1525ef746370bd4395336fa1bfd985553385146526508004bde29382bf3b2a87f67a25810e348;
    exp_z = 377'h1804a45c06da07bed259ca8e0c6f96942c9dd2cda0af7a141cee21cf08ee784ee00aa5cb42ac7bb9dba3626759d3eea;
    exp_t = 377'h030a65b8654d6c4696bbcde3586509d2918d7fdcfe8d6a7db2273286809936982643f47317ea98fd940ec17b76a865b;
    show_result;
    #`CLK_PERIOD;

    $finish;

    end

endmodule
