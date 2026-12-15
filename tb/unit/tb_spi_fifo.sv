// =============================================================================
//  tb_spi_fifo - self-checking unit test for spi_fifo
//
//  A queue reference model follows the same accept rules as the DUT and the
//  outputs are compared every cycle. Four phases drive the FIFO to full, to
//  empty, through random traffic and through flushes. A corner case that is
//  never hit counts as a failure.
// =============================================================================
module tb_spi_fifo;

  parameter  int WIDTH      = 16;
  parameter  int FIFO_DEPTH = 8;
  parameter  int CYCLES     = 2000;           // cycles per phase
  localparam int FAW        = $clog2(FIFO_DEPTH);

  logic             clk = 1'b0;
  logic             rst_n;
  logic             clr, push, pop;
  logic [WIDTH-1:0] data_in, data_out;
  logic             full, empty;
  logic [FAW:0]     level;

  spi_fifo #(.WIDTH(WIDTH), .FIFO_DEPTH(FIFO_DEPTH)) dut (.*);

  always #5 clk = ~clk;

`ifdef FSDB
  initial begin
    $fsdbDumpfile("waves.fsdb");
    $fsdbDumpvars(0, tb_spi_fifo, "+all");
  end
`endif

  // ------------------------------------------------------- reference model ---
  logic [WIDTH-1:0] model[$];
  int errors;
  int n_full, n_empty, n_push_full, n_pop_empty, n_both, n_clr;

  function automatic void check_outputs();
    if (empty !== (model.size() == 0)) begin
      errors++; $error("empty=%0b, model size=%0d", empty, model.size());
    end
    if (full !== (model.size() == FIFO_DEPTH)) begin
      errors++; $error("full=%0b, model size=%0d", full, model.size());
    end
    if (level !== model.size()) begin
      errors++; $error("level=%0d, model size=%0d", level, model.size());
    end
    if (model.size() > 0 && data_out !== model[0]) begin
      errors++; $error("data_out=%h, expected %h", data_out, model[0]);
    end
  endfunction

  // One cycle of random stimulus; the model is updated to the state expected
  // after the next rising edge.
  task automatic drive(int p_push, int p_pop, int p_clr);
    @(negedge clk);
    check_outputs();

    push    = ($urandom_range(99)  < p_push);
    pop     = ($urandom_range(99)  < p_pop);
    clr     = ($urandom_range(999) < p_clr);
    data_in = $urandom();

    if (full)                           n_full++;
    if (empty)                          n_empty++;
    if (push && full)                   n_push_full++;
    if (pop && empty)                   n_pop_empty++;
    if (push && pop && !full && !empty) n_both++;
    if (clr)                            n_clr++;

    if (clr) begin
      model.delete();
    end else begin
      bit pop_ok  = pop  && (model.size() > 0);
      bit push_ok = push && (model.size() < FIFO_DEPTH);
      if (pop_ok)  void'(model.pop_front());
      if (push_ok) model.push_back(data_in);
    end
  endtask

  // ------------------------------------------------------------------ test ---
  initial begin
    {clr, push, pop, data_in} = '0;
    rst_n = 1'b0;
    repeat (3) @(posedge clk);
    rst_n = 1'b1;

    repeat (CYCLES) drive(80, 20, 0);    // fill: full, push while full
    repeat (CYCLES) drive(20, 80, 0);    // drain: empty, pop while empty
    repeat (CYCLES) drive(50, 50, 0);    // random mixed traffic
    repeat (CYCLES) drive(60, 40, 20);   // occasional flushes (2 %)

    @(negedge clk);
    check_outputs();

    $display("FIFO_DEPTH=%0d full:%0d empty:%0d push@full:%0d pop@empty:%0d push+pop:%0d clr:%0d",
             FIFO_DEPTH, n_full, n_empty, n_push_full, n_pop_empty, n_both, n_clr);
    if (n_full == 0 || n_empty == 0 || n_push_full == 0 || n_pop_empty == 0 ||
        n_both == 0 || n_clr == 0) begin
      errors++; $error("Coverage hole: a corner case was never hit");
    end
    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED (%0d errors)", errors);
    $finish;
  end

  initial begin
    #1ms;
    $fatal(1, "Timeout");
  end

endmodule
