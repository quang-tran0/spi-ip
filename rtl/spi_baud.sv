// =============================================================================
//  spi_baud - SCLK generator (spec section 3.4)
//
//  Counts 0 .. BAUD.DIV and wraps. Each wrap gives a one-cycle tick that marks
//  the end of one SCLK half-period:  Th = (DIV + 1) pclk cycles.
//  The counter is held at 0 while en = 0 (shift engine idle), so every
//  transfer starts with a full half-period.
// =============================================================================
module spi_baud (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        en,           // shift engine not idle
  input  logic [15:0] div,          // BAUD.DIV
  output logic        tick          // end of one half-period
);

  logic [15:0] cnt;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)                  cnt <= '0;
    else if (!en || cnt == div)  cnt <= '0;
    else                         cnt <= cnt + 1'b1;
  end

  assign tick = en && (cnt == div);

endmodule
