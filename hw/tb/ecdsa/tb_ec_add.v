`timescale 1ns / 1ps

`define RESET_TIME 25
`define CLK_PERIOD 10
`define CLK_HALF 5

module tb_ec_add();

    // BLS12-377 modulus q and the curve constant k*R mod q
    localparam [376:0] Q  = 377'h1ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;
    localparam [376:0] KR = 377'h0c5e2f3c8bd4a6f76eaac1eeb5440814482f8d517faf2532624e377854a1bbf5646e689d0c1f552322c8dfd08894e0e;

    // Define internal regs and wires
    reg          clk;
    reg          resetn;
    reg          start;
    reg  [376:0] in_x1, in_y1, in_z1, in_t1;
    reg  [376:0] in_x2, in_y2, in_z2, in_t2;
    wire [376:0] out_x, out_y, out_z, out_t;
    wire         done;
    wire         busy;

    reg  [376:0] exp_x, exp_y, exp_z, exp_t;
    reg          result_ok;

    // Instantiating ec_add (single mul / single modadd inputs unused)
    ec_add dut (
        .clk       (clk    ),
        .resetn    (resetn ),
        .start     (start  ),
        .start_mul (1'b0   ),
        .start_mod (1'b0   ),
        .mod_sub   (1'b0   ),
        .in_px     (in_x1  ), .in_py (in_y1), .in_pz (in_z1), .in_pt (in_t1),
        .in_qx     (in_x2  ), .in_qy (in_y2), .in_qz (in_z2), .in_qt (in_t2),
        .in_q      (Q      ),
        .in_kr     (KR     ),
        .out_x     (out_x  ), .out_y (out_y), .out_z (out_z), .out_t (out_t),
        .out_ma    (       ),
        .done      (done   ),
        .busy      (busy   ));

    // Generate Clock
    initial begin
        clk = 0;
        forever #`CLK_HALF clk = ~clk;
    end

    // Initialize signals to zero
    initial begin
        start <= 0;
        in_x1 <= 0; in_y1 <= 0; in_z1 <= 0; in_t1 <= 0;
        in_x2 <= 0; in_y2 <= 0; in_z2 <= 0; in_t2 <= 0;
    end

    // Reset the circuit
    initial begin
        resetn = 0;
        #`RESET_TIME
        resetn = 1;
    end

    task perform_ec_add;
        input [376:0] x1, y1, z1, t1;
        input [376:0] x2, y2, z2, t2;
        begin
            in_x1 <= x1; in_y1 <= y1; in_z1 <= z1; in_t1 <= t1;
            in_x2 <= x2; in_y2 <= y2; in_z2 <= z2; in_t2 <= t2;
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

    $display("\nEC addition with testvector 1");

    // python testvectors.py EC_add 2026
    #`CLK_PERIOD;
    perform_ec_add(377'h0b6dde346383f98e55a5461a7da76dfa61c560644480a1ffb9762025bef092a02a7189db0a59e77ad40a59abbf403b0,
                   377'h0680908be301195eb68ade4a3b9181a93c7d105d7692b0baeca2c39bb3606afc574ff5d1456d95c8aa567f718849db6,
                   377'h17831172e2de658135788c471ad164fdac4e3b5dc3790bcb7b1455c0ac5bf9124e0431e73c62fe6a33b03d6baa402ea,
                   377'h019f3a082cfd4b92fbaf55bece6b8b2736ce7de67d32e065fc2a803a76583cedbe69a51e768951152498d25f2a47867,
                   377'h1614adf08f5d5e6db1a92e19a2ce3238898d99bf562bd5a91a64a9d78374e88cff63ad86796e7092326108f84b16ead,
                   377'h0c63144c1a67102a801a1826b777e3744133e12ac29e63de2da2c90a1c8cf6875acfcc3b19c8d5ffd8b5b67e2633693,
                   377'h06814d5c695bc0984dbfdcce885eb4c4ea8b37b8f4a09aa9effaf713b93a687cd8256cbfd9395cfc080e5ca9c1ead75,
                   377'h0f753491628a3865628a9662db3c30d7249c4f92359917ecf71d8cc91357d1ab44a3c7c916d2daf2f4ece0f7f51d11d);
    exp_x = 377'h14c0735d06b00785cb8caf4b0e75296967ddb423366f8f20d83cd714164565168d9e413fe6f981e26bbe159307c884c;
    exp_y = 377'h1184a6f28669563fbeae082958c436497b1211360a37ef581bc4277fa5b46c9b352cb5db5ae21a05c9a21473dd08b83;
    exp_z = 377'h10def2d46214983d0707b959c0b0f0cdb66dac0998f7ac9bfb3cef0207a7f3e0c691e75117e32e6c3f4781ade8ee6f8;
    exp_t = 377'h05f29f830e55a78c9e830697d178309b1cdf2f7ee949bb27e2625dd4450416d8bca78227f8c808b85973da3752831ec;
    show_result;
    #`CLK_PERIOD;


    $display("\nEC addition with testvector 2");

    // python testvectors.py EC_add 1
    #`CLK_PERIOD;
    perform_ec_add(377'h183315f7500db7442908eae461aa5fa3470bfe0a361fb51e3fe01491cc625e3e938c5efa2baa3621af67b122bec30fa,
                   377'h10868846e32c6281af712d24e51525879035dfea121304322b0b082691ee1be10a5750b804f0b1ce1f5278bda358f59,
                   377'h07b85e01b2b30f84b0ad26d13a37b84bbd4a0caaf0e90553668f0a82ae538b1654a516295c257ff82647fe7e3d2415b,
                   377'h1615bd957eb8772b1bce2f3e10f092ad7ecfefb0990060cad5b970905cb6ee7f731de19a06711be9237cdf8a1b82ea1,
                   377'h0224043a39d9370cf07a4ca4fc5338d901895036ab1c4083c0be494da6ad64b3e9b78993e0497b3f62e6ab3e00094cc,
                   377'h141f0cfb49aaf86bbe34603051db08c3608d3bf5059a1aabb9824500e1c03c37f25b796fa789e5931f269cfba833ec2,
                   377'h00b7ccd03b7802750fcbc2a37a2d105f4b28def4cc9bc513286a7072e28965b8fab8f971b4ef1b59e13713e4a824199,
                   377'h16e92140d95da713d308bd9c86fc769fd9d26e2a67ef24a615edbcd5737a8fd9383f1063d0e5f4cb74bb93bc8003560);
    exp_x = 377'h09447a491b9f3ff4824a7c3aa9a55b56d971f9d2850c63d7161d44da8cf82cdaa4e1ec96079850b76ce38a10888b9a6;
    exp_y = 377'h132ec1db3518fef9c39b47bb95a57ce224e93a4cef66eff4bb2355ef32f0bc55950e4726f43a7692a5c95e6cb47651c;
    exp_z = 377'h0fa0343fa0df6aec660d552fd40c04f7491fbe916a77765e0711d25bbae2e41f7d23767333fb4ffc9d3745549424393;
    exp_t = 377'h037c2a4000e3e54d0f973f0d0f38df0e3bd0af58621de69c3fe1af3af566dff80fe073129c536e9e87052baeb74111a;
    show_result;
    #`CLK_PERIOD;


    $display("\nEC addition with testvector 3");

    // python testvectors.py EC_add 2
    perform_ec_add(377'h01e98c6db4a37ae4130d34ba5f55c64639ba19c64aa1598e5b50698d30d7d36befd5a47ca520bd0e76389a1a043f651,
                   377'h11d801a573f78c7304537d5d9002605bd457307c0101c8636488ba5f74092551490d1e6ab96d999f9013c06cb7dce8e,
                   377'h0529858d2969c678089300ec66aab6e9bd077b1f4dd293e29a9b5d45ae3f609b0e6b4c9083e5e91952ffbbb7ad9e1d8,
                   377'h0e19125187fc9e5c16051547f8c460cb259f4d9142ba606e1087fd73b9c0803270c280a89912b48fa2f280e36e85209,
                   377'h06018aee20d163be443e8f9b04e58912ea4cc107fa6f27adbdfb7ae116bee07b0aebb3e19081c7e9ad99d1e8948ff7d,
                   377'h0159c7e6ae52f06e2ac4dd95f663fac981288a04dce5537b266453acb92659e037c5aec30b3c2d10b260768b511a525,
                   377'h0bb2fd3b232b16e347d0891007ae08e12cb2f559c317a88a410f58541285597af332ca6916ee167d0ef63038f07675f,
                   377'h13733ec9a77eaa80a74a96a18bff82e6e8bb462c0773cfed4240a3dd8cbe878dda1066a084eae14dddf5a6e0491d2e7);
    exp_x = 377'h1280719e6d6778392d3e72f17232b3c304d54590f56d38ea4e6d7a5d9e86d2448746437afe528dee2b88778130906b3;
    exp_y = 377'h12362ec5497576a0099e29fe15f6eba8c748a1d43ff79e38ec401be2e798296d2317550f6f17494e9a62d9ab8228846;
    exp_z = 377'h15d238bf43ab4f1000b042ac61a6ab8d7c21eb3332822026c93422d4ee42ba3e5d89f4e45d7e0b9bac8df68750a02bc;
    exp_t = 377'h09806e95f30078658f52411e11a322a4c661d94251b1686dbeb7399eb1b068a02ba45477bc0111a710cf83456efe45f;
    show_result;
    #`CLK_PERIOD;

    $finish;

    end

endmodule
