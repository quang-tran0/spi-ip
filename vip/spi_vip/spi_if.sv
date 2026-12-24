// =============================================================================
//  spi_if - SPI bus seen by the slave model.
//  ss_n is 8 bits wide (maximum NUM_SS, spec table 2.1); bits not driven by
//  the DUT are tied high in the testbench.
// =============================================================================
interface spi_if;
  logic       sclk;
  logic       mosi;
  logic       miso;
  logic [7:0] ss_n;
endinterface
