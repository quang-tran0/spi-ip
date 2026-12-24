// =============================================================================
//  spi_pkg - SPI slave VIP
// =============================================================================
package spi_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "spi_cfg.sv"
  `include "spi_seq_item.sv"
  typedef uvm_sequencer #(spi_seq_item) spi_sequencer;
  `include "spi_slave_driver.sv"
  `include "spi_monitor.sv"
  `include "spi_agent.sv"
endpackage
