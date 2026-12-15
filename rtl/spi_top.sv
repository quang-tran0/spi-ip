// =============================================================================
//  spi_top - SPI IP top level (spec fig. 1.1 and table 2.3)
// =============================================================================
module spi_top #(
  parameter  int FIFO_DEPTH = 8,                 // 2..256, power of two
  parameter  int NUM_SS     = 4,                 // 1..8
  localparam int FAW        = $clog2(FIFO_DEPTH)
) (
  // clock and reset
  input  logic              pclk,
  input  logic              presetn,

  // APB bus
  input  logic              psel,
  input  logic              penable,
  input  logic              pwrite,
  input  logic [7:0]        paddr,
  input  logic [31:0]       pwdata,
  output logic [31:0]       prdata,
  output logic              pready,
  output logic              pslverr,

  // SPI
  output logic              sclk_o,
  output logic              mosi_o,
  input  logic              miso_i,
  output logic [NUM_SS-1:0] ss_n_o,

  // interrupt
  output logic              intr_o
);

  // synopsys translate_off
  initial begin
    if (NUM_SS < 1 || NUM_SS > 8)
      $fatal(1, "spi_top: NUM_SS=%0d must be in 1..8", NUM_SS);
  end
  // synopsys translate_on

  // ---------------------------------------------------------- interconnect ---
  logic [3:0]  ctrl_dfs;
  logic        ctrl_cpha, ctrl_cpol, ctrl_lsbf, ctrl_tmod, ctrl_loop, ctrl_ass;
  logic        enable_en, fifo_clr, busy;
  logic [15:0] baud_div;
  logic [NUM_SS-1:0] ss_sel;
  logic        baud_en, tick;

  logic        tx_push, tx_pop, tx_full, tx_empty;
  logic [15:0] tx_wdata, tx_rdata;
  logic [FAW:0] tx_level;

  logic        rx_push, rx_pop, rx_full, rx_empty;
  logic [15:0] rx_wdata, rx_rdata;
  logic [FAW:0] rx_level;

  // -------------------------------------------------------- register file ---
  spi_regs #(.FIFO_DEPTH(FIFO_DEPTH), .NUM_SS(NUM_SS)) u_regs (
    .clk       (pclk),
    .rst_n     (presetn),
    .psel      (psel),
    .penable   (penable),
    .pwrite    (pwrite),
    .paddr     (paddr),
    .pwdata    (pwdata),
    .prdata    (prdata),
    .pready    (pready),
    .pslverr   (pslverr),
    .ctrl_dfs  (ctrl_dfs),
    .ctrl_cpha (ctrl_cpha),
    .ctrl_cpol (ctrl_cpol),
    .ctrl_lsbf (ctrl_lsbf),
    .ctrl_tmod (ctrl_tmod),
    .ctrl_loop (ctrl_loop),
    .ctrl_ass  (ctrl_ass),
    .enable_en (enable_en),
    .baud_div  (baud_div),
    .ss_sel    (ss_sel),
    .fifo_clr  (fifo_clr),
    .tx_push   (tx_push),
    .tx_wdata  (tx_wdata),
    .tx_full   (tx_full),
    .tx_empty  (tx_empty),
    .tx_level  (tx_level),
    .rx_pop    (rx_pop),
    .rx_rdata  (rx_rdata),
    .rx_full   (rx_full),
    .rx_empty  (rx_empty),
    .rx_level  (rx_level),
    .rx_push   (rx_push),
    .busy      (busy),
    .intr_o    (intr_o)
  );

  // ---------------------------------------------------------------- FIFOs ---
  spi_fifo #(.WIDTH(16), .FIFO_DEPTH(FIFO_DEPTH)) u_tx_fifo (
    .clk      (pclk),
    .rst_n    (presetn),
    .clr      (fifo_clr),
    .push     (tx_push),
    .pop      (tx_pop),
    .data_in  (tx_wdata),
    .data_out (tx_rdata),
    .full     (tx_full),
    .empty    (tx_empty),
    .level    (tx_level)
  );

  spi_fifo #(.WIDTH(16), .FIFO_DEPTH(FIFO_DEPTH)) u_rx_fifo (
    .clk      (pclk),
    .rst_n    (presetn),
    .clr      (fifo_clr),
    .push     (rx_push),
    .pop      (rx_pop),
    .data_in  (rx_wdata),
    .data_out (rx_rdata),
    .full     (rx_full),
    .empty    (rx_empty),
    .level    (rx_level)
  );

  // -------------------------------------------------------- SCLK generator ---
  spi_baud u_baud (
    .clk   (pclk),
    .rst_n (presetn),
    .en    (baud_en),
    .div   (baud_div),
    .tick  (tick)
  );

  // ---------------------------------------------------------- shift engine ---
  spi_shift #(.NUM_SS(NUM_SS)) u_shift (
    .clk       (pclk),
    .rst_n     (presetn),
    .enable_en (enable_en),
    .ctrl_dfs  (ctrl_dfs),
    .ctrl_cpha (ctrl_cpha),
    .ctrl_cpol (ctrl_cpol),
    .ctrl_lsbf (ctrl_lsbf),
    .ctrl_tmod (ctrl_tmod),
    .ctrl_loop (ctrl_loop),
    .ctrl_ass  (ctrl_ass),
    .ss_sel    (ss_sel),
    .baud_en   (baud_en),
    .tick      (tick),
    .tx_empty  (tx_empty),
    .tx_data   (tx_rdata),
    .tx_pop    (tx_pop),
    .rx_push   (rx_push),
    .rx_data   (rx_wdata),
    .busy      (busy),
    .sclk_o    (sclk_o),
    .mosi_o    (mosi_o),
    .ss_n_o    (ss_n_o),
    .miso_i    (miso_i)
  );

endmodule
