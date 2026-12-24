// =============================================================================
//  spi_cfg - frame format the slave model and the monitor expect.
//  Sequences must update it whenever they program CTRL / SS in the DUT.
// =============================================================================
class spi_cfg extends uvm_object;

  bit          cpol;             // CTRL.CPOL
  bit          cpha;             // CTRL.CPHA
  bit          lsbf;             // CTRL.LSBF
  int unsigned n_bits = 8;       // frame size N = CTRL.DFS + 1 (min 4)
  int unsigned ss_idx = 0;       // ss_n line this slave answers on

  `uvm_object_utils_begin(spi_cfg)
    `uvm_field_int(cpol,   UVM_ALL_ON)
    `uvm_field_int(cpha,   UVM_ALL_ON)
    `uvm_field_int(lsbf,   UVM_ALL_ON)
    `uvm_field_int(n_bits, UVM_ALL_ON | UVM_DEC)
    `uvm_field_int(ss_idx, UVM_ALL_ON | UVM_DEC)
  `uvm_object_utils_end

  function new(string name = "spi_cfg");
    super.new(name);
  endfunction

  // set the format from a CTRL.DFS value (DFS 0..2 behave as 3)
  function void set_dfs(int unsigned dfs);
    n_bits = (dfs < 3) ? 4 : dfs + 1;
  endfunction

  // keep only the N bits of a frame
  function bit [15:0] mask(bit [15:0] w);
    return w & 16'((32'h1 << n_bits) - 1);
  endfunction

endclass
