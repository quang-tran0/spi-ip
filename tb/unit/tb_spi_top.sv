// =============================================================================
//  tb_spi_top - smoke test of the whole IP through the APB bus
//
//  Not a full verification (that is the UVM environment, spec chapter 6); it
//  only checks that the blocks are connected and the basic flow works:
//    1. reset values of all registers (spec table 4.1)
//    2. pslverr on an unmapped offset
//    3. CTRL / BAUD locked while ENABLE.EN = 1
//    4. loopback transfer: pre-fill DR, enable, wait BUSY = 0, read back
//    5. RX underflow sets RISR.RXU, intr_o follows IMR, ICR clears it
// =============================================================================
module tb_spi_top;

  parameter  int FIFO_DEPTH = 8;
  parameter  int NUM_SS     = 4;

  // register offsets (spec table 4.1)
  localparam logic [7:0] CTRL   = 8'h00, ENABLE = 8'h04, BAUD = 8'h08, SS   = 8'h0C,
                         FTL    = 8'h10, FLR    = 8'h14, STATUS = 8'h18, IMR = 8'h1C,
                         ISR    = 8'h20, RISR   = 8'h24, ICR  = 8'h28, DR   = 8'h2C;

  logic              pclk = 1'b0;
  logic              presetn;
  logic              psel, penable, pwrite;
  logic [7:0]        paddr;
  logic [31:0]       pwdata, prdata;
  logic              pready, pslverr;
  logic              sclk_o, mosi_o, miso_i;
  logic [NUM_SS-1:0] ss_n_o;
  logic              intr_o;

  spi_top #(.FIFO_DEPTH(FIFO_DEPTH), .NUM_SS(NUM_SS)) dut (.*);

  always #5 pclk = ~pclk;

`ifdef FSDB
  initial begin
    $fsdbDumpfile("waves.fsdb");
    $fsdbDumpvars(0, tb_spi_top, "+all");
  end
`endif

  int errors;

  // ------------------------------------------------------------- APB BFM ---
  task automatic apb_write(logic [7:0] addr, logic [31:0] data, output logic err);
    @(posedge pclk); #1;
    psel = 1'b1; penable = 1'b0; pwrite = 1'b1; paddr = addr; pwdata = data;
    @(posedge pclk); #1;
    penable = 1'b1;
    @(negedge pclk);
    err = pslverr;
    @(posedge pclk); #1;
    psel = 1'b0; penable = 1'b0;
  endtask

  task automatic apb_read(logic [7:0] addr, output logic [31:0] data, output logic err);
    @(posedge pclk); #1;
    psel = 1'b1; penable = 1'b0; pwrite = 1'b0; paddr = addr;
    @(posedge pclk); #1;
    penable = 1'b1;
    @(negedge pclk);
    data = prdata;
    err  = pslverr;
    @(posedge pclk); #1;
    psel = 1'b0; penable = 1'b0;
  endtask

  task automatic wr(logic [7:0] addr, logic [31:0] data);
    logic err;
    apb_write(addr, data, err);
    if (err) begin errors++; $error("pslverr on write to %h", addr); end
  endtask

  task automatic check(logic [7:0] addr, logic [31:0] exp, string what);
    logic [31:0] d;
    logic        err;
    apb_read(addr, d, err);
    if (err) begin errors++; $error("pslverr on read of %h", addr); end
    if (d !== exp) begin
      errors++; $error("%s: read %h from %h, expected %h", what, d, addr, exp);
    end
  endtask

  // ------------------------------------------------------------------ test ---
  logic [7:0] data [4] = '{8'hA5, 8'h3C, 8'hFF, 8'h01};   // loopback frames

  initial begin
    logic [31:0] d;
    logic        err;

    {psel, penable, pwrite, paddr, pwdata} = '0;
    miso_i  = 1'b0;
    presetn = 1'b0;
    repeat (3) @(posedge pclk);
    presetn = 1'b1;

    // 1. reset values
    check(CTRL,   32'h0000_0207, "CTRL reset");
    check(ENABLE, 32'h0,         "ENABLE reset");
    check(BAUD,   32'h0,         "BAUD reset");
    check(SS,     32'h0,         "SS reset");
    check(FTL,    32'h0,         "FTL reset");
    check(FLR,    32'h0,         "FLR reset");
    check(STATUS, 32'h0000_0006, "STATUS reset");
    check(IMR,    32'h0,         "IMR reset");
    check(ISR,    32'h0,         "ISR reset");
    check(RISR,   32'h0,         "RISR reset");
    check(ICR,    32'h0,         "ICR reads 0");
    check(DR,     32'h0,         "DR reset");
    if (ss_n_o !== '1 || sclk_o !== 1'b0 || intr_o !== 1'b0) begin
      errors++; $error("pins not at reset values");
    end

    // 2. unmapped offset
    apb_read(8'h30, d, err);
    if (!err || d !== 32'h0) begin errors++; $error("no pslverr on read of 0x30"); end
    apb_write(8'hFC, 32'hFFFF_FFFF, err);
    if (!err) begin errors++; $error("no pslverr on write to 0xFC"); end

    // 4. loopback: mode 0, 8-bit, LOOP = 1, ASS = 1, f_sclk = f_pclk / 4
    wr(CTRL, (1 << 9) | (1 << 8) | 7);
    wr(BAUD, 1);
    wr(SS,   1);
    foreach (data[i]) wr(DR, data[i]);
    check(FLR, 32'h0000_0004, "FLR after pre-fill");
    wr(ENABLE, 1);

    // 3. CTRL / BAUD locked while enabled
    wr(CTRL, 32'h0);
    wr(BAUD, 32'h1234);
    check(CTRL, (1 << 9) | (1 << 8) | 7, "CTRL locked");
    check(BAUD, 32'h1, "BAUD locked");

    // wait for the transfer: STATUS.BUSY = 0 and TX FIFO empty (TFE)
    do apb_read(STATUS, d, err); while (d[0] || !d[2]);
    check(FLR, 32'h0004_0000, "FLR after transfer");
    foreach (data[i]) check(DR, data[i], "loopback data");

    // 5. RX underflow and interrupt
    check(DR, 32'h0, "DR read while empty");
    check(RISR, 32'h0000_0005, "RISR: TXE + RXU");     // TXE: EN=1, level 0 <= TFT 0
    if (intr_o !== 1'b0) begin errors++; $error("intr_o high while masked"); end
    wr(IMR, 32'h0000_0004);                            // enable RXU only
    @(posedge pclk);
    if (intr_o !== 1'b1) begin errors++; $error("intr_o low with RXU enabled"); end
    check(ISR, 32'h0000_0004, "ISR: RXU");
    wr(ICR, 32'h0000_0004);
    check(RISR, 32'h0000_0001, "RISR after ICR");
    if (intr_o !== 1'b0) begin errors++; $error("intr_o high after ICR"); end

    // disable flushes FIFOs
    wr(ENABLE, 0);
    check(STATUS, 32'h0000_0006, "STATUS after disable");

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED (%0d errors)", errors);
    $finish;
  end

  initial begin
    #1ms;
    $fatal(1, "Timeout");
  end

endmodule
