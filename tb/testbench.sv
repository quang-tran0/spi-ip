// =============================================================================
//  testbench - UVM top module of the SPI IP
//
//  Clock, reset, the DUT, the VIP interfaces and run_test(). Until the APB VIP
//  exists, the APB inputs are held idle; the TODOs show where apb_if goes.
// =============================================================================
`timescale 1ns/1ps

module testbench;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import spi_test_pkg::*;

  localparam int FIFO_DEPTH = 8;
  localparam int NUM_SS     = 4;

  // ------------------------------------------------------- clock and reset ---
  logic pclk = 1'b0;
  logic presetn;

  always #5 pclk = ~pclk;                        // 100 MHz

  initial begin
    presetn = 1'b0;
    repeat (5) @(posedge pclk);
    presetn = 1'b1;
  end

  // ---------------------------------------------------------- DUT signals ---
  // TODO APB VIP: replace with   apb_if apb (pclk, presetn);
  logic              psel = 1'b0, penable = 1'b0, pwrite = 1'b0;
  logic [7:0]        paddr  = '0;
  logic [31:0]       pwdata = '0;
  logic [31:0]       prdata;
  logic              pready, pslverr;

  // SPI bus seen by the slave VIP; unused slave selects stay high
  spi_if spi ();
  if (NUM_SS < 8) begin : g_ss_tie
    assign spi.ss_n[7:NUM_SS] = '1;
  end

  logic              intr;

  // ------------------------------------------------------------------ DUT ---
  spi_top #(.FIFO_DEPTH(FIFO_DEPTH), .NUM_SS(NUM_SS)) dut (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (psel),
    .penable (penable),
    .pwrite  (pwrite),
    .paddr   (paddr),
    .pwdata  (pwdata),
    .prdata  (prdata),
    .pready  (pready),
    .pslverr (pslverr),
    .sclk_o  (spi.sclk),
    .mosi_o  (spi.mosi),
    .miso_i  (spi.miso),
    .ss_n_o  (spi.ss_n[NUM_SS-1:0]),
    .intr_o  (intr)
  );

  // ------------------------------------------------------------- UVM start ---
  initial begin
    // TODO: uvm_config_db#(virtual apb_if)::set(null, "uvm_test_top.*", "vif", apb);
    uvm_config_db#(virtual spi_if)::set(null, "uvm_test_top.*", "vif", spi);
    run_test();                                  // test name from +UVM_TESTNAME
  end

`ifdef FSDB
  initial begin
    $fsdbDumpfile("waves.fsdb");
    $fsdbDumpvars(0, testbench, "+all");
  end
`endif

endmodule
