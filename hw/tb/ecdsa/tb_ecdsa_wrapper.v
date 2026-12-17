`timescale 1ns / 1ps

`define HUGE_WAIT   300
`define LONG_WAIT   100
`define RESET_TIME   25
`define CLK_PERIOD   10
`define CLK_HALF      5

module tb_ecdsa_wrapper();

  reg           clk         ;
  reg           resetn      ;
  wire [3:0]    leds        ;

  reg  [16:0]   mem_addr    = 'b0 ;
  reg  [1023:0] mem_din     = 'b0 ;
  wire [1023:0] mem_dout    ;
  reg  [127:0]  mem_we      = 'b0 ;

  reg  [ 11:0] axil_araddr  ;
  wire         axil_arready ;
  reg          axil_arvalid ;
  reg  [ 11:0] axil_awaddr  ;
  wire         axil_awready ;
  reg          axil_awvalid ;
  reg          axil_bready  ;
  wire [  1:0] axil_bresp   ;
  wire         axil_bvalid  ;
  wire [ 31:0] axil_rdata   ;
  reg          axil_rready  ;
  wire [  1:0] axil_rresp   ;
  wire         axil_rvalid  ;
  reg  [ 31:0] axil_wdata   ;
  wire         axil_wready  ;
  reg  [  3:0] axil_wstrb   ;
  reg          axil_wvalid  ;

  tb_ecdsa_project_wrapper dut (
    .clk                 ( clk           ),
    .leds                ( leds          ),
    .resetn              ( resetn        ),
    .s_axi_csrs_araddr   ( axil_araddr   ),
    .s_axi_csrs_arready  ( axil_arready  ),
    .s_axi_csrs_arvalid  ( axil_arvalid  ),
    .s_axi_csrs_awaddr   ( axil_awaddr   ),
    .s_axi_csrs_awready  ( axil_awready  ),
    .s_axi_csrs_awvalid  ( axil_awvalid  ),
    .s_axi_csrs_bready   ( axil_bready   ),
    .s_axi_csrs_bresp    ( axil_bresp    ),
    .s_axi_csrs_bvalid   ( axil_bvalid   ),
    .s_axi_csrs_rdata    ( axil_rdata    ),
    .s_axi_csrs_rready   ( axil_rready   ),
    .s_axi_csrs_rresp    ( axil_rresp    ),
    .s_axi_csrs_rvalid   ( axil_rvalid   ),
    .s_axi_csrs_wdata    ( axil_wdata    ),
    .s_axi_csrs_wready   ( axil_wready   ),
    .s_axi_csrs_wstrb    ( axil_wstrb    ),
    .s_axi_csrs_wvalid   ( axil_wvalid   ),
    .mem_clk             ( clk           ),
    .mem_addr            ( mem_addr      ),
    .mem_din             ( mem_din       ),
    .mem_dout            ( mem_dout      ),
    .mem_en              ( 1'b1          ),
    .mem_rst             (~resetn        ),
    .mem_we              ( mem_we        ));

  // Generate Clock
  initial begin
      clk = 0;
      forever #`CLK_HALF clk = ~clk;
  end

  // Initialize signals to zero
  initial begin
    axil_araddr  <= 'b0;
    axil_arvalid <= 'b0;
    axil_awaddr  <= 'b0;
    axil_awvalid <= 'b0;
    axil_bready  <= 'b0;
    axil_rready  <= 'b0;
    axil_wdata   <= 'b0;
    axil_wstrb   <= 'b0;
    axil_wvalid  <= 'b0;
  end

  // Reset the circuit
  initial begin
      resetn = 0;
      #`RESET_TIME
      resetn = 1;
  end

  // Read from specified register
  task reg_read;
    input [11:0] reg_address;
    output [31:0] reg_data;
    begin
      // Channel AR
      axil_araddr  <= reg_address;
      axil_arvalid <= 1'b1;
      wait (axil_arready);
      #`CLK_PERIOD;
      axil_arvalid <= 1'b0;
      // Channel R
      axil_rready  <= 1'b1;
      wait (axil_rvalid);
      reg_data <= axil_rdata;
      #`CLK_PERIOD;
      axil_rready  <= 1'b0;
      $display("[READ]  reg[%x] <= %x", reg_address, axil_rdata);
      #`CLK_PERIOD;
      #`RESET_TIME;
    end
  endtask

  // Write to specified register
  task reg_write;
    input [11:0] reg_address;
    input [31:0] reg_data;
    begin
      // Channel AW
      axil_awaddr <= reg_address;
      axil_awvalid <= 1'b1;
      // Channel W
      axil_wdata  <= reg_data;
      axil_wstrb  <= 4'b1111;
      axil_wvalid <= 1'b1;
      // Channel AW
      wait (axil_awready);
      #`CLK_PERIOD;
      axil_awvalid <= 1'b0;
      // Channel W
      wait (axil_wready);
      #`CLK_PERIOD;
      axil_wvalid <= 1'b0;
      // Channel B
      axil_bready <= 1'b1;
      wait (axil_bvalid);
      #`CLK_PERIOD;
      axil_bready <= 1'b0;
      $display("[WRITE] reg[%x] <= %x", reg_address, reg_data);
      #`CLK_PERIOD;
      #`RESET_TIME;
    end
  endtask

  // Write to given address in memory (byte address, multiple of 128)
  task mem_write;
    input [  16:0] address;
    input [1023:0] data;
    begin
      mem_addr <= address;
      mem_din  <= data;
      mem_we   <= {128{1'b1}};
      #`CLK_PERIOD;
      mem_we   <= {128{1'b0}};
      $display("[WRITE] mem[%x] <= %x", address, data);
      #`CLK_PERIOD;
    end
  endtask

  // Read from given address in memory
  task mem_read;
    input  [  16:0] address;
    output [1023:0] data;
    begin
      mem_addr <= address;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      data = mem_dout;
      $display("[READ]  mem[%x] => %x", address, mem_dout);
    end
  endtask

  // Byte Addresses of 32-bit input registers (SW to HW)
  localparam  COMMAND = 0, // r0
              RXADDR  = 4, // r1
              TXADDR  = 8; // r2

  // Byte Addresses of 32-bit output registers (HW to SW)
  localparam  STATUS  = 0, // r0
              CYCLES  = 4; // r1: Montgomery cycle count

  // Byte addresses of 1024-bit (128-byte) memory slots
  localparam  MEM_A   = 17'h000,
              MEM_B   = 17'h080,
              MEM_M   = 17'h100,
              MEM_OUT = 17'h180;

  reg [31:0]   reg_status;
  reg [31:0]   reg_cycles;
  reg [1023:0] res;
  reg [376:0]  expected;
  reg          result_ok;

  // One Montgomery multiplication (op 0) through CSRs + DMA, result read into res
  task perform_mul;
    input [1023:0] a;
    input [1023:0] b;
    input [1023:0] m;
    begin
      mem_write(MEM_A, a);
      mem_write(MEM_B, b);
      mem_write(MEM_M, m);

      reg_write(RXADDR, {15'b0, MEM_A});
      reg_write(TXADDR, {15'b0, MEM_OUT});

      // Start: op = 0 (MONT), bit 0 = start
      reg_write(COMMAND, 32'h00000001);

      // Poll done
      reg_read(STATUS, reg_status);
      while (reg_status[0] == 1'b0) begin
        #`LONG_WAIT;
        reg_read(STATUS, reg_status);
      end

      reg_read(CYCLES, reg_cycles);
      $display("Montgomery multiplier took %0d cycles", reg_cycles);

      // Back to idle
      reg_write(COMMAND, 32'h00000000);
      reg_read(STATUS, reg_status);
      while (reg_status[1] == 1'b0) begin
        #`LONG_WAIT;
        reg_read(STATUS, reg_status);
      end

      mem_read(MEM_OUT, res);
    end
  endtask

  initial begin

    #`LONG_WAIT

    $display("\nMontgomery multiplication with testvector 1");

    // python testvectors.py multiplication 2026 (official vector)
    perform_mul(1024'h04720ec535c2b907cf6ae8fe8641f3a8198151301468620cd17bc69812efa0841f731bd68fb250cb6bc3c0c7361cc60,
                1024'h16a80c5c63b1654b311f9a4f0855d7dc4e4e7a7b9cab28eb1b5d83f97227bb0f09ca9e07aac096a397b90ae2e733f51,
                1024'h1b74337881dd202c86f86acec471e0a24985ac7cd5dd52f929730e8cdd725df7d00d11d1be6e8479040dc68f9059177);
    expected  = 377'h11a07e0b1b13a39d571209998e9a97666a3add572ca862cd0d34f7b413afc3d279aa64781efe47a2db68455f212a786;
    result_ok = (expected==res[376:0]);
    $display("result calculated=%x", res[376:0]);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-res[376:0]);


    $display("\nMontgomery multiplication with testvector 2");

    // python testvectors.py multiplication 1
    perform_mul(1024'h01b8a55b0f9f0ec9a380d9663d7e16cd96fe122a8b4f1e212c00772de94d88c20060be12d6c3abb0a05600685e8916a,
                1024'h0d07020c5b8695ee00b13b98bfb7aa172c5f3f5702915d66a6ab12f5f5fb7048142eb8c8837de3d99f8364b9bbd7275,
                1024'h108fdf501b93e63e66c6e844aed030c61606436db4ffcbb6eec116e1df61006ae2ab0260b537e7c7a65f0407a6e75f5);
    expected  = 377'h05752257d8d92ab267903ab686f246ef68c9e433d3ec09cfb625deb2c101d25f04b770b72b0e9c66ee79cf720168b8a;
    result_ok = (expected==res[376:0]);
    $display("result calculated=%x", res[376:0]);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-res[376:0]);


    $display("\nMontgomery multiplication with testvector 3");

    // python testvectors.py multiplication 2
    perform_mul(1024'h12225959377f1ba914e1339a824d28fcb6a79f152a83cd5330ac236a6d8a592c3de20bc5d99cabb52e3f66df09a8ba9,
                1024'h1a18a38ca5b2a1449dac9000db71fd4a5709e7c893c06f4dfc55f452df01ff7034721ec7b7ad1b81a9fcbb8fa9d363b,
                1024'h1c4ed50cdfcd2a40f8b3c863a3aab61ff227d6daa1bd7f1c606f42f536f6053f2e95251a315d2f0ee18f9b78e4bdc5f);
    expected  = 377'h013bc141e6e56a9597108c1f9cf5e6b33398c0fbc5830999113873ea13aaf9570946ad13136f5905c6383e1c672202e;
    result_ok = (expected==res[376:0]);
    $display("result calculated=%x", res[376:0]);
    $display("result expected  =%x", expected);
    $display("error            =%x", expected-res[376:0]);

    $finish;

  end
endmodule
