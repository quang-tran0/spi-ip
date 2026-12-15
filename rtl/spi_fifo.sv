// =============================================================================
//  spi_fifo - synchronous FIFO for the TX and RX paths (spec section 3.7)
//
//  * First-word fall-through: data_out always shows the oldest entry.
//  * A push while full and a pop while empty are ignored; the register file
//    raises TXO / RXO / RXU for those cases.
//  * clr empties the FIFO (ENABLE.EN written to 0) and wins over push / pop.
//  * FIFO_DEPTH must be a power of two, 2..256 (spec table 2.1).
// =============================================================================
module spi_fifo #(
  parameter  int WIDTH      = 16,
  parameter  int FIFO_DEPTH = 8,
  localparam int FAW        = $clog2(FIFO_DEPTH)
) (
  input  logic             clk,
  input  logic             rst_n,

  input  logic             clr,
  input  logic             push,
  input  logic             pop,
  input  logic [WIDTH-1:0] data_in,

  output logic [WIDTH-1:0] data_out,
  output logic             full,
  output logic             empty,
  output logic [FAW:0]     level          // 0 .. FIFO_DEPTH (FLR.TXFL / RXFL)
);

  // synopsys translate_off
  initial begin
    if (FIFO_DEPTH < 2 || FIFO_DEPTH > 256 || (FIFO_DEPTH & (FIFO_DEPTH - 1)) != 0)
      $fatal(1, "spi_fifo: FIFO_DEPTH=%0d must be a power of two in 2..256", FIFO_DEPTH);
  end
  // synopsys translate_on

  logic [WIDTH-1:0] mem [FIFO_DEPTH];
  logic [FAW:0]     wptr, rptr;           // extra MSB tells full from empty

  logic do_push, do_pop;
  assign do_push = push && !full  && !clr;
  assign do_pop  = pop  && !empty && !clr;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wptr <= '0;
      rptr <= '0;
    end else if (clr) begin
      wptr <= '0;
      rptr <= '0;
    end else begin
      if (do_push) wptr <= wptr + 1'b1;
      if (do_pop)  rptr <= rptr + 1'b1;
    end
  end

  always_ff @(posedge clk) begin
    if (do_push) mem[wptr[FAW-1:0]] <= data_in;
  end

  assign level    = wptr - rptr;
  assign empty    = (wptr == rptr);
  assign full     = (wptr[FAW] != rptr[FAW]) && (wptr[FAW-1:0] == rptr[FAW-1:0]);
  assign data_out = mem[rptr[FAW-1:0]];

endmodule
