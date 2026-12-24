// =============================================================================
//  spi_seq_item - one SPI frame.
//  Driver side : miso_data is the word the slave returns.
//  Monitor side: both words as observed on the bus, plus the format used.
// =============================================================================
class spi_seq_item extends uvm_sequence_item;

  rand bit [15:0] miso_data;
  bit      [15:0] mosi_data;
  int unsigned    n_bits;
  int unsigned    ss_idx;
  bit             cpol, cpha, lsbf;

  `uvm_object_utils_begin(spi_seq_item)
    `uvm_field_int(miso_data, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(mosi_data, UVM_ALL_ON | UVM_HEX)
    `uvm_field_int(n_bits,    UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(ss_idx,    UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(cpol,      UVM_ALL_ON)
    `uvm_field_int(cpha,      UVM_ALL_ON)
    `uvm_field_int(lsbf,      UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "spi_seq_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("SS%0d N=%0d mode%0d%s MOSI=0x%04h MISO=0x%04h", ss_idx, n_bits,
                     {cpol, cpha}, lsbf ? " LSB" : "", mosi_data, miso_data);
  endfunction

endclass
