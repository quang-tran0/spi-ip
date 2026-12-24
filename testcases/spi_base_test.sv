// =============================================================================
//  spi_base_test - common base of all tests
//
//  * builds spi_env
//  * prints the component tree
//  * prints "TEST PASSED" / "TEST FAILED" from the UVM error count; the run
//    scripts grep the log for "TEST PASSED"
// =============================================================================
class spi_base_test extends uvm_test;
  `uvm_component_utils(spi_base_test)

  spi_env env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = spi_env::type_id::create("env", this);
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    uvm_top.print_topology();
  endfunction

  function void report_phase(uvm_phase phase);
    uvm_report_server svr = uvm_report_server::get_server();
    int n_err = svr.get_severity_count(UVM_ERROR) + svr.get_severity_count(UVM_FATAL);
    if (n_err == 0) `uvm_info("RESULT", "TEST PASSED", UVM_NONE)
    else            `uvm_info("RESULT", $sformatf("TEST FAILED (%0d errors)", n_err), UVM_NONE)
  endfunction

endclass
