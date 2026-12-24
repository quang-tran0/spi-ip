// =============================================================================
//  spi_env - top-level UVM environment of the SPI IP (spec section 6.1)
//
//  Components are added as the VIPs and models are written; each TODO marks
//  where a component is created and connected.
// =============================================================================
class spi_env extends uvm_env;
  `uvm_component_utils(spi_env)

  spi_agent        spi_agt;      // SPI slave VIP
  spi_cfg          spi_c;        // frame format shared by driver and monitor

  // TODO APB VIP   : apb_agent        apb_agt;
  // TODO RAL       : spi_reg_block    rm;
  //                  reg2apb_adapter  adapter;
  //                  uvm_reg_predictor #(apb_seq_item) predictor;
  // TODO checking  : spi_scoreboard   sb;
  //                  spi_coverage     cov;
  // TODO sequences : spi_vsequencer   vsqr;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    // one spi_cfg object for the agent; sequences change it through env.spi_c
    spi_c = spi_cfg::type_id::create("spi_c");
    uvm_config_db#(spi_cfg)::set(this, "spi_agt.*", "cfg", spi_c);
    spi_agt = spi_agent::type_id::create("spi_agt", this);

    // apb_agt = apb_agent::type_id::create("apb_agt", this);
    // rm      = spi_reg_block::type_id::create("rm");  rm.build();  rm.reset();
    // sb      = spi_scoreboard::type_id::create("sb", this);
    // cov     = spi_coverage::type_id::create("cov", this);
    // vsqr    = spi_vsequencer::type_id::create("vsqr", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    // rm.default_map.set_sequencer(apb_agt.sequencer, adapter);
    // apb_agt.monitor.ap.connect(predictor.bus_in);
    // apb_agt.monitor.ap.connect(sb.apb_imp);
    // spi_agt.monitor.ap.connect(sb.spi_imp);
    // spi_agt.monitor.ap.connect(cov.analysis_export);
  endfunction

endclass
