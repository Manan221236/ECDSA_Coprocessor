// ecdsa.v -- wrapper that exposes the coprocessor operations to software.
//
// CSRs (word index, the C code uses HWreg[index]):
//   rin0  command : bit 0 = start, bits 11:8 = op. Write 0 after done to return to idle.
//   rin1  base address of the input block  (128-byte aligned)
//   rin2  base address of the output block (128-byte aligned)
//   rout0 status  : {27'b0, bad_op, busy, dma_error, idle, done}
//   rout1 cycles the core took for the last operation (start -> done, DMA excluded)
//   rout2 debug   : {28'b0, FSM state}
//
// Ops. Input word i is at rin1 + i*128, output word i at rin2 + i*128. Each word is a
// 1024-bit DMA word holding the value in its LSBs, zero padded above.
//
//   op  name    command  input words                              output words
//   0   MONT    0x001    a, b, m                                  a*b*R^-1 mod m
//   1   ECADD   0x101    q, kR, Px,Py,Pz,Pt, Ex,Ey,Ez,Et          X,Y,Z,T of P + E
//   2   ECMUL   0x201    q, kR, Px,Py,Pz,Pt, scalar               X,Y,Z,T of scalar * P
//   3   MODADD  0x301    a, b, m                                  a+b mod m
//   4   MODSUB  0x401    a, b, m                                  a-b mod m
//
// R = 2^377, kR = (curve k)*R mod q. MONT and MOD*: m may be any odd modulus < 2^377;
// MOD* need a,b < m, MONT needs b < m and a < 2^377. An unknown op goes straight to done
// with bad_op set, without any DMA. Command 0x001 with a,b,m at rin1 is the original protocol.

module ecdsa (
    input  wire          clk,
    input  wire          resetn,
    output wire   [ 3:0] leds,

    // input registers                     // output registers
    input  wire   [31:0] rin0,             output wire   [31:0] rout0,
    input  wire   [31:0] rin1,             output wire   [31:0] rout1,
    input  wire   [31:0] rin2,             output wire   [31:0] rout2,
    input  wire   [31:0] rin3,             output wire   [31:0] rout3,
    input  wire   [31:0] rin4,             output wire   [31:0] rout4,
    input  wire   [31:0] rin5,             output wire   [31:0] rout5,
    input  wire   [31:0] rin6,             output wire   [31:0] rout6,
    input  wire   [31:0] rin7,             output wire   [31:0] rout7,

    // dma signals
    input  wire [1023:0] dma_rx_data,      output wire [1023:0] dma_tx_data,
    output wire [  31:0] dma_rx_address,   output wire [  31:0] dma_tx_address,
    output reg           dma_rx_start,     output reg           dma_tx_start,
    input  wire          dma_done,
    input  wire          dma_idle,
    input  wire          dma_error
  );

  assign leds = 4'b0;

  localparam [3:0] OP_MONT   = 4'd0,
                   OP_ECADD  = 4'd1,
                   OP_ECMUL  = 4'd2,
                   OP_MODADD = 4'd3,
                   OP_MODSUB = 4'd4;

  // ---------------------------------------------------------------- CSRs
  wire       cmd_start = rin0[0];
  wire [3:0] cmd_op    = rin0[11:8];
  wire       cmd_valid = (cmd_op <= OP_MODSUB);

  reg  [31:0] core_cycles = 32'd0;
  wire [31:0] status;
  wire [3:0]  state_dbg;
  assign rout0 = status;
  assign rout1 = core_cycles;
  assign rout2 = {28'b0, state_dbg};
  assign rout3 = 32'b0;
  assign rout4 = 32'b0;
  assign rout5 = 32'b0;
  assign rout6 = 32'b0;
  assign rout7 = 32'b0;

  // ---------------------------------------------------------------- states
  localparam
    STATE_IDLE       = 4'd0,
    STATE_RX         = 4'd1,
    STATE_RX_WAIT    = 4'd2,
    STATE_RX_NEXT    = 4'd3,   // wait for DMA idle before the next read
    STATE_CORE_START = 4'd4,
    STATE_CORE_WAIT  = 4'd5,
    STATE_TX         = 4'd6,
    STATE_TX_WAIT    = 4'd7,
    STATE_DONE       = 4'd8,
    STATE_TX_NEXT    = 4'd9;   // wait for DMA idle before the next write

  reg [3:0] state = STATE_IDLE;
  reg [3:0] next_state;
  assign state_dbg = state;

  reg [3:0] op     = OP_MONT;  // latched at start
  reg       bad_op = 1'b0;

  // MONT, MODADD and MODSUB use the a, b, m layout and return one word.
  wire single = (op == OP_MONT) | (op == OP_MODADD) | (op == OP_MODSUB);

  reg [3:0] rx_idx = 4'd0;     // index of the input word being fetched
  reg [1:0] tx_idx = 2'd0;     // index of the output word being written

  wire [3:0] rx_last = single            ? 4'd2 :
                       (op == OP_ECMUL)  ? 4'd6 : 4'd9;
  wire [1:0] tx_last = single ? 2'd0 : 2'd3;

  assign dma_rx_address = rin1 + {rx_idx, 7'b0};   // base + idx*128
  assign dma_tx_address = rin2 + {tx_idx, 7'b0};

  // ---------------------------------------------------------------- operand registers
  reg [376:0] reg_q  = 377'd0, reg_kr = 377'd0;
  reg [376:0] reg_px = 377'd0, reg_py = 377'd0, reg_pz = 377'd0, reg_pt = 377'd0;
  reg [376:0] reg_ex = 377'd0, reg_ey = 377'd0, reg_ez = 377'd0, reg_et = 377'd0;

  // Input word -> register. a and b go to two registers each: the multiplier takes
  // (Ez, Pz) and the modular adder (Py, Px), and neither needs an extra mux that way.
  wire rx_hs = (state == STATE_RX_WAIT) & dma_done;
  wire [376:0] rx_val = dma_rx_data[376:0];

  always @(posedge clk) if (rx_hs) begin
    if (rx_idx == (single ? 4'd2 : 4'd0)) reg_q  <= rx_val;
    if (!single && rx_idx == 4'd1)        reg_kr <= rx_val;
    if (rx_idx == (single ? 4'd1 : 4'd2)) reg_px <= rx_val;  // b
    if (rx_idx == (single ? 4'd0 : 4'd3)) reg_py <= rx_val;  // a
    if (rx_idx == (single ? 4'd1 : 4'd4)) reg_pz <= rx_val;  // b
    if (!single && rx_idx == 4'd5)        reg_pt <= rx_val;
    if (!single && rx_idx == 4'd6)        reg_ex <= rx_val;  // also the scalar of ECMUL
    if (!single && rx_idx == 4'd7)        reg_ey <= rx_val;
    if (rx_idx == (single ? 4'd0 : 4'd8)) reg_ez <= rx_val;  // a
    if (!single && rx_idx == 4'd9)        reg_et <= rx_val;
  end

  // ---------------------------------------------------------------- core
  reg  core_start = 1'b0;
  wire core_done;
  wire [376:0] core_x, core_y, core_z, core_t;

  ec_mult #(.KW(256)) u_core (
    .clk    (clk),
    .resetn (resetn),
    .start  (core_start),
    .in_op  (op[2:0]),
    .in_k   (reg_ex[255:0]),
    .in_px  (reg_px), .in_py (reg_py), .in_pz (reg_pz), .in_pt (reg_pt),
    .in_ex  (reg_ex), .in_ey (reg_ey), .in_ez (reg_ez), .in_et (reg_et),
    .in_q   (reg_q),
    .in_kr  (reg_kr),
    .out_x  (core_x), .out_y (core_y), .out_z (core_z), .out_t (core_t),
    .done   (core_done),
    .busy   ()
  );

  // Single-word results are always in core_t. The core holds its result until the next start.
  reg [376:0] tx_val;
  always @(*) begin
    case (single ? 2'd3 : tx_idx)
      2'd0:    tx_val = core_x;
      2'd1:    tx_val = core_y;
      2'd2:    tx_val = core_z;
      default: tx_val = core_t;
    endcase
  end
  assign dma_tx_data = {647'b0, tx_val};   // 1024 - 377 = 647

  // ---------------------------------------------------------------- next-state logic
  always @(*) begin
    next_state = state;
    case (state)
      STATE_IDLE:       if (cmd_start)    next_state = cmd_valid ? STATE_RX : STATE_DONE;
      STATE_RX:         if (~dma_idle)    next_state = STATE_RX_WAIT;
      STATE_RX_WAIT:    if (dma_done)     next_state = (rx_idx == rx_last) ? STATE_CORE_START
                                                                           : STATE_RX_NEXT;
      STATE_RX_NEXT:    if (dma_idle)     next_state = STATE_RX;
      STATE_CORE_START:                   next_state = STATE_CORE_WAIT;
      STATE_CORE_WAIT:  if (core_done)    next_state = STATE_TX;
      STATE_TX:         if (~dma_idle)    next_state = STATE_TX_WAIT;
      STATE_TX_WAIT:    if (dma_done)     next_state = (tx_idx == tx_last) ? STATE_DONE
                                                                           : STATE_TX_NEXT;
      STATE_TX_NEXT:    if (dma_idle)     next_state = STATE_TX;
      STATE_DONE:       if (~cmd_start)   next_state = STATE_IDLE;
      default:                            next_state = STATE_IDLE;
    endcase
  end

  always @(posedge clk)
    state <= (~resetn) ? STATE_IDLE : next_state;

  // ---------------------------------------------------------------- start pulses
  always @(posedge clk) begin
    dma_rx_start <= 1'b0;
    dma_tx_start <= 1'b0;
    core_start   <= 1'b0;
    case (state)
      STATE_RX:         dma_rx_start <= 1'b1;
      STATE_TX:         dma_tx_start <= 1'b1;
      STATE_CORE_START: core_start   <= 1'b1;
    endcase
  end

  // ---------------------------------------------------------------- op / word counters
  always @(posedge clk) begin
    if (~resetn) begin
      rx_idx <= 4'd0;
      tx_idx <= 2'd0;
      op     <= OP_MONT;
      bad_op <= 1'b0;
    end else begin
      if (state == STATE_IDLE) begin
        rx_idx <= 4'd0;
        tx_idx <= 2'd0;
        if (cmd_start) begin
          op     <= cmd_op;
          bad_op <= ~cmd_valid;
        end
      end
      if (rx_hs)
        rx_idx <= rx_idx + 4'd1;
      if ((state == STATE_TX_WAIT) && dma_done)
        tx_idx <= tx_idx + 2'd1;
    end
  end

  // ---------------------------------------------------------------- cycle counter (debug / report)
  reg counting = 1'b0;
  always @(posedge clk) begin
    if (~resetn) begin
      counting    <= 1'b0;
      core_cycles <= 32'd0;
    end else if (core_start) begin
      counting    <= 1'b1;
      core_cycles <= 32'd0;
    end else if (core_done) begin
      counting    <= 1'b0;
    end else if (counting) begin
      core_cycles <= core_cycles + 32'd1;
    end
  end

  // ---------------------------------------------------------------- status
  wire isStateIdle = (state == STATE_IDLE);
  wire isStateDone = (state == STATE_DONE);
  wire isBusy      = ~isStateIdle & ~isStateDone;
  assign status = {27'b0, bad_op, isBusy, dma_error, isStateIdle, isStateDone};

endmodule
