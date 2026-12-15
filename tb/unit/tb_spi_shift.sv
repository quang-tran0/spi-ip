// =============================================================================
//  tb_spi_shift - self-checking unit test for spi_shift (spec sections 3.5, 3.6)
//
//  DUT: spi_shift, driven by a real spi_baud and a real spi_fifo (TX side).
//  A behavioural SPI slave on ss_n_o[0]:
//    * samples MOSI on the sampling edges and rebuilds each frame,
//    * drives MISO on the launch edges with a random word per frame,
//    * checks every SCLK half-period = Th = (DIV+1) pclk cycles, including
//      SS fall -> first edge and last edge -> SS rise (hold).
//  Checks:
//    * every MOSI frame equals the word written to the TX FIFO (N bits),
//    * every rx_push carries the slave word (or the MOSI word in loopback),
//    * no rx_push in transmit-only mode,
//    * SCLK idles at CPOL and SS is released after each burst,
//    * manual slave select follows SS.SEL while enabled.
//  Runs all CPOL / CPHA / LSBF combinations, several frame sizes and dividers.
// =============================================================================
module tb_spi_shift;

  parameter  int NUM_SS     = 4;
  parameter  int FIFO_DEPTH = 8;
  localparam int FAW        = $clog2(FIFO_DEPTH);
  localparam int TCLK       = 10;                 // pclk period, ns

  // ------------------------------------------------------------- signals ---
  logic              clk = 1'b0;
  logic              rst_n;
  logic              enable_en;
  logic [3:0]        ctrl_dfs;
  logic              ctrl_cpha, ctrl_cpol, ctrl_lsbf, ctrl_tmod, ctrl_loop, ctrl_ass;
  logic [NUM_SS-1:0] ss_sel;
  logic              baud_en, tick;
  logic [15:0]       baud_div;
  logic              tx_empty, tx_pop, tx_full;
  logic [15:0]       tx_data;
  logic              rx_push;
  logic [15:0]       rx_data;
  logic              busy;
  logic              sclk_o, mosi_o, miso_i;
  logic [NUM_SS-1:0] ss_n_o;

  // TB side of the TX FIFO
  logic              tx_push;
  logic [15:0]       tx_wdata;

  // ----------------------------------------------------------------- DUTs ---
  spi_fifo #(.WIDTH(16), .FIFO_DEPTH(FIFO_DEPTH)) u_tx_fifo (
    .clk(clk), .rst_n(rst_n), .clr(1'b0),
    .push(tx_push), .pop(tx_pop), .data_in(tx_wdata),
    .data_out(tx_data), .full(tx_full), .empty(tx_empty), .level()
  );

  spi_baud u_baud (.clk(clk), .rst_n(rst_n), .en(baud_en), .div(baud_div), .tick(tick));

  spi_shift #(.NUM_SS(NUM_SS)) dut (.*);

  always #(TCLK/2) clk = ~clk;

`ifdef FSDB
  initial begin
    $fsdbDumpfile("waves.fsdb");
    $fsdbDumpvars(0, tb_spi_shift, "+all");
  end
`endif

  // ------------------------------------------------------------- helpers ---
  int errors;
  int n_frames_tx, n_frames_rx;

  function automatic int nbits();             // N = DFS + 1, DFS 0..2 -> 4
    return (ctrl_dfs < 3) ? 4 : ctrl_dfs + 1;
  endfunction

  function automatic logic [15:0] nmask(logic [15:0] w);
    return w & 16'((32'h1 << nbits()) - 1);
  endfunction

  function automatic int th_ns();             // one half-period
    return (baud_div + 1) * TCLK;
  endfunction

  // --------------------------------------------------------- slave model ---
  logic [15:0] exp_mosi[$];                   // words written to the TX FIFO
  logic [15:0] exp_rx[$];                     // words the DUT must push to RX
  logic [15:0] slave_word, mon_word;
  int          edge_cnt, n_samp, s_bit;
  time         last_evt;

  function automatic logic slave_bit(int idx);   // idx-th bit sent in a frame
    return ctrl_lsbf ? slave_word[idx] : slave_word[nbits() - 1 - idx];
  endfunction

  function automatic void new_frame();
    edge_cnt   = 0;
    n_samp     = 0;
    s_bit      = 0;
    mon_word   = '0;
    slave_word = nmask($urandom());
  endfunction

  function automatic void frame_done();
    logic [15:0] exp;
    n_frames_tx++;
    if (exp_mosi.size() == 0) begin
      errors++; $error("MOSI frame %h received but none expected", mon_word);
    end else begin
      exp = exp_mosi.pop_front();
      if (mon_word !== exp) begin
        errors++; $error("MOSI frame %h, expected %h", mon_word, exp);
      end
    end
    if (!ctrl_tmod) exp_rx.push_back(ctrl_loop ? mon_word : slave_word);
  endfunction

  function automatic void check_th(string what);
    if ($time - last_evt != th_ns()) begin
      errors++;
      $error("%s: interval %0t, expected %0d ns (DIV=%0d)", what, $time - last_evt, th_ns(), baud_div);
    end
    last_evt = $time;
  endfunction

  // SS falls: a new burst starts
  always @(negedge ss_n_o[0]) begin
    if (rst_n && ctrl_ass) begin
      new_frame();
      last_evt = $time;
      if (!ctrl_cpha) begin                   // CPHA = 0: first bit now
        miso_i = slave_bit(0);
        s_bit  = 1;
      end
    end
  end

  // SS rises: one Th after the last edge (HOLD)
  always @(posedge ss_n_o[0]) begin
    if (rst_n && ctrl_ass && $time > 0) check_th("last edge -> SS rise");
  end

  // every SCLK edge while selected
  always @(sclk_o) begin
    if (rst_n && !ss_n_o[0] && ctrl_ass) begin
      logic lead, sample;
      edge_cnt++;
      check_th("SCLK half-period");
      lead   = edge_cnt[0];                   // odd edges are leading
      sample = ctrl_cpha ? !lead : lead;

      if (sample) begin
        n_samp++;
        if (ctrl_lsbf) mon_word[n_samp - 1] = mosi_o;
        else           mon_word = {mon_word[14:0], mosi_o};
        if (n_samp == nbits()) frame_done();
      end else if (ctrl_cpha) begin           // CPHA = 1: launch on leading edge
        miso_i = slave_bit(s_bit);
        s_bit++;
      end else if (edge_cnt != 2 * nbits()) begin   // CPHA = 0: trailing edge
        miso_i = slave_bit(s_bit);
        s_bit++;
      end

      // end of frame: a back-to-back frame may follow under the same SS
      if (edge_cnt == 2 * nbits()) begin
        new_frame();
        if (!ctrl_cpha) begin
          miso_i = slave_bit(0);
          s_bit  = 1;
        end
      end
    end
  end

  // RX side
  always @(posedge clk) begin
    if (rst_n && rx_push) begin
      n_frames_rx++;
      if (exp_rx.size() == 0) begin
        errors++; $error("rx_push with %h but no frame expected", rx_data);
      end else begin
        logic [15:0] exp;
        exp = exp_rx.pop_front();
        if (rx_data !== exp) begin
          errors++; $error("rx_data %h, expected %h", rx_data, exp);
        end
      end
    end
  end

  // -------------------------------------------------------------- stimulus ---
  task automatic run_burst(bit cpol, bit cpha, bit lsbf, int dfs, int div,
                           bit tmod, bit loop, int frames);
    int timeout;
    @(negedge clk);
    enable_en = 1'b0;
    {ctrl_cpol, ctrl_cpha, ctrl_lsbf} = {cpol, cpha, lsbf};
    ctrl_dfs  = dfs;
    ctrl_tmod = tmod;
    ctrl_loop = loop;
    ctrl_ass  = 1'b1;
    ss_sel    = 'b1;
    baud_div  = div;
    repeat (2) @(negedge clk);

    // pre-fill the TX FIFO while disabled (spec section 3.9)
    for (int i = 0; i < frames; i++) begin
      tx_push  = 1'b1;
      tx_wdata = $urandom();
      exp_mosi.push_back(nmask(tx_wdata));
      @(negedge clk);
    end
    tx_push = 1'b0;

    enable_en = 1'b1;
    timeout = 0;
    do begin
      @(negedge clk);
      timeout++;
    end while ((busy || !tx_empty) && timeout < 100000);
    repeat (2) @(negedge clk);                 // let the last rx_push happen

    if (timeout >= 100000) begin
      errors++; $error("burst did not finish");
    end
    if (exp_mosi.size() != 0) begin
      errors++; $error("%0d MOSI frames missing", exp_mosi.size());
      exp_mosi.delete();
    end
    if (exp_rx.size() != 0) begin
      errors++; $error("%0d RX frames missing", exp_rx.size());
      exp_rx.delete();
    end
    if (sclk_o !== cpol) begin
      errors++; $error("SCLK idles at %0b, CPOL=%0b", sclk_o, cpol);
    end
    if (ss_n_o !== '1) begin
      errors++; $error("SS not released after burst: %b", ss_n_o);
    end
    enable_en = 1'b0;
  endtask

  task automatic check_manual_ss();
    @(negedge clk);
    enable_en = 1'b0;
    ctrl_ass  = 1'b0;
    ss_sel    = 4'b0101;
    repeat (2) @(negedge clk);
    if (ss_n_o !== '1) begin errors++; $error("manual SS active while disabled"); end
    enable_en = 1'b1;
    repeat (2) @(negedge clk);
    if (ss_n_o !== ~ss_sel) begin
      errors++; $error("manual SS = %b, expected %b", ss_n_o, ~ss_sel);
    end
    enable_en = 1'b0;
    repeat (2) @(negedge clk);
    if (ss_n_o !== '1) begin errors++; $error("manual SS not released"); end
    ctrl_ass = 1'b1;
  endtask

  // ------------------------------------------------------------------ test ---
  int int_dfs_list[] = '{0, 3, 7, 8, 15};      // DFS 0 behaves as 3
  int int_div_list[] = '{0, 1, 3};

  initial begin
    {enable_en, ctrl_cpha, ctrl_cpol, ctrl_lsbf, ctrl_tmod, ctrl_loop} = '0;
    ctrl_dfs = 4'd7;
    ctrl_ass = 1'b1;
    ss_sel   = '0;
    baud_div = '0;
    tx_push  = 1'b0;
    tx_wdata = '0;
    miso_i   = 1'b0;
    rst_n    = 1'b0;
    repeat (3) @(posedge clk);
    rst_n = 1'b1;

    // all modes x bit order x frame sizes x dividers
    foreach (int_dfs_list[d])
      for (int m = 0; m < 8; m++)
        foreach (int_div_list[v])
          run_burst(m[0], m[1], m[2], int_dfs_list[d], int_div_list[v], 0, 0, 3);

    // a full FIFO back-to-back
    run_burst(0, 0, 0, 7, 1, 0, 0, FIFO_DEPTH);
    run_burst(1, 1, 1, 15, 0, 0, 0, FIFO_DEPTH);

    // loopback and transmit-only
    run_burst(0, 0, 0, 7,  2, 0, 1, 4);
    run_burst(1, 1, 1, 11, 0, 0, 1, 4);
    run_burst(0, 1, 0, 7,  1, 1, 0, 4);

    check_manual_ss();

    $display("MOSI frames checked: %0d, RX frames checked: %0d", n_frames_tx, n_frames_rx);
    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED (%0d errors)", errors);
    $finish;
  end

  initial begin
    #10ms;
    $fatal(1, "Timeout");
  end

endmodule
