// =============================================================================
//  tb_spi_baud - self-checking unit test for spi_baud (spec section 3.4)
//
//  For several BAUD.DIV values checks that:
//    * tick is never high while en = 0;
//    * after en rises, tick is high exactly every DIV + 1 cycles, the first
//      time DIV + 1 cycles after en (a full half-period);
//    * dropping en mid-count restarts the count from 0.
// =============================================================================
module tb_spi_baud;

  logic        clk = 1'b0;
  logic        rst_n;
  logic        en;
  logic [15:0] div;
  logic        tick;

  spi_baud dut (.*);

  always #5 clk = ~clk;

`ifdef FSDB
  initial begin
    $fsdbDumpfile("waves.fsdb");
    $fsdbDumpvars(0, tb_spi_baud, "+all");
  end
`endif

  int errors;

  // Run with en = 1 for 'cycles' cycles starting from a cleared counter and
  // check tick against the expected period.
  task automatic check_period(int d, int cycles);
    @(negedge clk);
    div = d;
    en  = 1'b1;
    for (int c = 1; c <= cycles; c++) begin
      // c-th cycle since en rose: tick expected when c is a multiple of DIV+1
      if (tick !== ((c % (d + 1)) == 0)) begin
        errors++;
        $error("DIV=%0d cycle %0d: tick=%0b, expected %0b", d, c, tick, (c % (d + 1)) == 0);
      end
      @(negedge clk);
    end
  endtask

  task automatic check_idle(int cycles);
    @(negedge clk);
    en = 1'b0;
    repeat (cycles) begin
      @(negedge clk);
      if (tick !== 1'b0) begin
        errors++; $error("tick high while en = 0");
      end
    end
  endtask

  initial begin
    en  = 1'b0;
    div = '0;
    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n = 1'b1;

    check_idle(5);
    check_period(0,   20);  check_idle(3);
    check_period(1,   20);  check_idle(3);
    check_period(2,   30);  check_idle(3);
    check_period(5,   60);  check_idle(3);
    check_period(17,  90);  check_idle(3);
    check_period(100, 404); check_idle(3);

    // drop en in the middle of a count, then check a clean restart
    check_period(9, 4);
    check_idle(1);
    check_period(9, 40);
    check_idle(3);

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED (%0d errors)", errors);
    $finish;
  end

  initial begin
    #1ms;
    $fatal(1, "Timeout");
  end

endmodule
