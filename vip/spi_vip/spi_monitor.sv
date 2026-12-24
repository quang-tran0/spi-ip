// =============================================================================
//  spi_monitor - rebuilds MOSI and MISO frames while a slave select is low and
//  publishes one spi_seq_item per frame.
//  Checks: SCLK is at CPOL when SS falls; SS is not released mid-frame.
// =============================================================================
class spi_monitor extends uvm_monitor;
  `uvm_component_utils(spi_monitor)

  virtual spi_if                    vif;
  spi_cfg                           cfg;
  uvm_analysis_port #(spi_seq_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual spi_if not set for spi_monitor")
    if (!uvm_config_db#(spi_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "spi_cfg not set for spi_monitor")
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(vif.ss_n);
      for (int i = 0; i < 8; i++) begin
        if (vif.ss_n[i] === 1'b0) begin
          burst(i);
          break;
        end
      end
    end
  endtask

  task burst(int idx);
    bit [15:0] mo = '0;
    bit [15:0] mi = '0;
    int        edges = 0;
    int        nsamp = 0;
    logic      last_sclk;
    bit        lead, sample;

    last_sclk = vif.sclk;
    if (vif.sclk !== cfg.cpol)
      `uvm_error("SPI_MON", $sformatf("SS%0d fell with SCLK=%0b, CPOL=%0b", idx, vif.sclk, cfg.cpol))

    forever begin
      @(vif.sclk or vif.ss_n);
      if (vif.ss_n[idx] !== 1'b0) break;
      if (vif.sclk === last_sclk) continue;
      last_sclk = vif.sclk;
      edges++;
      lead   = edges[0];
      sample = cfg.cpha ? !lead : lead;

      if (sample) begin
        nsamp++;
        if (cfg.lsbf) begin
          mo[nsamp - 1] = vif.mosi;
          mi[nsamp - 1] = vif.miso;
        end else begin
          mo = {mo[14:0], vif.mosi};
          mi = {mi[14:0], vif.miso};
        end
        if (nsamp == cfg.n_bits) begin
          publish(mo, mi, idx);
          nsamp = 0;
          mo    = '0;
          mi    = '0;
        end
      end
      if (edges == 2 * cfg.n_bits) edges = 0;
    end

    if (nsamp != 0)
      `uvm_error("SPI_MON", $sformatf("SS%0d released after %0d of %0d bits", idx, nsamp, cfg.n_bits))
  endtask

  function void publish(bit [15:0] mo, bit [15:0] mi, int idx);
    spi_seq_item t = spi_seq_item::type_id::create("t");
    t.mosi_data = mo;
    t.miso_data = mi;
    t.n_bits    = cfg.n_bits;
    t.ss_idx    = idx;
    t.cpol      = cfg.cpol;
    t.cpha      = cfg.cpha;
    t.lsbf      = cfg.lsbf;
    `uvm_info("SPI_MON", t.convert2string(), UVM_HIGH)
    ap.write(t);
  endfunction

endclass
