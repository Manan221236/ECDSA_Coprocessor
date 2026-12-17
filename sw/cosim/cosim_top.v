// Top level for the C/RTL co-simulation (host PC only). Not part of the Vivado project.
// interfacer + ecdsa, with the AXI ports left to the C++ harness.
module cosim_top (
  input  wire clk, input wire resetn,
  output wire         awvalid, input wire awready, output wire [31:0] awaddr,
  output wire         wvalid,  input wire wready,  output wire [1023:0] wdata,
  input  wire         bvalid,  output wire bready,
  output wire         arvalid, input wire arready, output wire [31:0] araddr,
  input  wire         rvalid,  output wire rready, input wire [1023:0] rdata,
  input  wire         csr_awvalid, output wire csr_awready, input wire [11:0] csr_awaddr,
  input  wire         csr_wvalid,  output wire csr_wready,  input wire [31:0] csr_wdata,
  output wire         csr_bvalid,  input wire csr_bready,
  input  wire         csr_arvalid, output wire csr_arready, input wire [11:0] csr_araddr,
  output wire         csr_rvalid,  input wire csr_rready,   output wire [31:0] csr_rdata,
  output wire         dma_error_out
);
  wire [31:0] c0,c1,c2,c3,c4,c5,c6,c7, f0,f1,f2,f3,f4,f5,f6,f7;
  wire dma_rx_start, dma_tx_start, dma_done, dma_idle, dma_error;
  wire [1023:0] dma_rx_data, dma_tx_data;
  wire [31:0] dma_rx_address, dma_tx_address;
  assign dma_error_out = dma_error;

  interfacer u_if (
    .aclk(clk), .aresetn(resetn),
    .m_axi_dma_awvalid(awvalid), .m_axi_dma_awready(awready), .m_axi_dma_awaddr(awaddr),
    .m_axi_dma_awlen(), .m_axi_dma_awburst(),
    .m_axi_dma_wvalid(wvalid), .m_axi_dma_wready(wready), .m_axi_dma_wdata(wdata), .m_axi_dma_wlast(),
    .m_axi_dma_bvalid(bvalid), .m_axi_dma_bready(bready),
    .m_axi_dma_arvalid(arvalid), .m_axi_dma_arready(arready), .m_axi_dma_araddr(araddr),
    .m_axi_dma_arlen(), .m_axi_dma_arburst(),
    .m_axi_dma_rvalid(rvalid), .m_axi_dma_rready(rready), .m_axi_dma_rdata(rdata), .m_axi_dma_rlast(rready & rvalid),
    .s_axi_csrs_awvalid(csr_awvalid), .s_axi_csrs_awready(csr_awready), .s_axi_csrs_awaddr(csr_awaddr),
    .s_axi_csrs_wvalid(csr_wvalid), .s_axi_csrs_wready(csr_wready), .s_axi_csrs_wdata(csr_wdata), .s_axi_csrs_wstrb(4'hf),
    .s_axi_csrs_bvalid(csr_bvalid), .s_axi_csrs_bready(csr_bready), .s_axi_csrs_bresp(),
    .s_axi_csrs_arvalid(csr_arvalid), .s_axi_csrs_arready(csr_arready), .s_axi_csrs_araddr(csr_araddr),
    .s_axi_csrs_rvalid(csr_rvalid), .s_axi_csrs_rready(csr_rready), .s_axi_csrs_rdata(csr_rdata), .s_axi_csrs_rresp(),
    .csr0_c2f(c0), .csr1_c2f(c1), .csr2_c2f(c2), .csr3_c2f(c3), .csr4_c2f(c4), .csr5_c2f(c5), .csr6_c2f(c6), .csr7_c2f(c7),
    .csr0_f2c(f0), .csr1_f2c(f1), .csr2_f2c(f2), .csr3_f2c(f3), .csr4_f2c(f4), .csr5_f2c(f5), .csr6_f2c(f6), .csr7_f2c(f7),
    .dma_c2f_start(dma_rx_start), .dma_f2c_start(dma_tx_start),
    .dma_c2f_data(dma_rx_data), .dma_f2c_data(dma_tx_data),
    .dma_c2f_addr(dma_rx_address), .dma_f2c_addr(dma_tx_address),
    .dma_done(dma_done), .dma_idle(dma_idle), .dma_error(dma_error));

  ecdsa u_ecdsa (
    .clk(clk), .resetn(resetn), .leds(),
    .rin0(c0), .rin1(c1), .rin2(c2), .rin3(c3), .rin4(c4), .rin5(c5), .rin6(c6), .rin7(c7),
    .rout0(f0), .rout1(f1), .rout2(f2), .rout3(f3), .rout4(f4), .rout5(f5), .rout6(f6), .rout7(f7),
    .dma_rx_data(dma_rx_data), .dma_tx_data(dma_tx_data),
    .dma_rx_address(dma_rx_address), .dma_tx_address(dma_tx_address),
    .dma_rx_start(dma_rx_start), .dma_tx_start(dma_tx_start),
    .dma_done(dma_done), .dma_idle(dma_idle), .dma_error(dma_error));
endmodule
