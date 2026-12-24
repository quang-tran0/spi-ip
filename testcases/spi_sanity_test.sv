// =============================================================================
//  spi_sanity_test - checks that the environment builds and the simulation
//  runs: reset, a few hundred cycles, then end. No traffic yet (no VIP).
// =============================================================================
class spi_sanity_test extends spi_base_test;
  `uvm_component_utils(spi_sanity_test)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    `uvm_info("SANITY", "environment up, waiting 1 us", UVM_LOW)
    #1us;
    phase.drop_objection(this);
  endtask

endclass
