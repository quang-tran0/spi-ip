// =============================================================================
//  spi_slave_driver - reactive SPI slave on ss_n[cfg.ss_idx]
//
//  Drives MISO on the launch edges (spec table 3.2):
//    CPHA = 0: first bit as soon as the frame starts, next bits on trailing edges
//    CPHA = 1: every bit on a leading edge
//  Frames follow each other under one SS (back-to-back, spec section 3.6.2).
//  The word of each frame comes from a sequence item if one is waiting
//  (try_next_item), otherwise it is random.
// =============================================================================
class spi_slave_driver extends uvm_driver #(spi_seq_item);
  `uvm_component_utils(spi_slave_driver)

  virtual spi_if vif;
  spi_cfg        cfg;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual spi_if not set for spi_slave_driver")
    if (!uvm_config_db#(spi_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("NOCFG", "spi_cfg not set for spi_slave_driver")
  endfunction

  task run_phase(uvm_phase phase);
    vif.miso = 1'b0;
    forever begin
      @(vif.ss_n);
      if (vif.ss_n[cfg.ss_idx] === 1'b0) burst();
    end
  endtask

  // word for the next frame
  task next_word(output bit [15:0] w);
    seq_item_port.try_next_item(req);
    if (req != null) begin
      w = cfg.mask(req.miso_data);
      seq_item_port.item_done();
    end else begin
      w = cfg.mask($urandom());
    end
  endtask

  // put the i-th bit of the frame on MISO
  function void drive_bit(bit [15:0] w, int i);
    vif.miso = cfg.lsbf ? w[i] : w[cfg.n_bits - 1 - i];
  endfunction

  // one SS-low period, possibly several back-to-back frames
  task burst();
    bit [15:0] w;
    int        edges  = 0;
    int        bitpos = 0;
    logic      last_sclk;
    bit        lead;

    last_sclk = vif.sclk;
    next_word(w);
    if (!cfg.cpha) begin
      drive_bit(w, 0);
      bitpos = 1;
    end

    forever begin
      @(vif.sclk or vif.ss_n);
      if (vif.ss_n[cfg.ss_idx] !== 1'b0) break;      // burst ended
      if (vif.sclk === last_sclk) continue;          // not an SCLK edge
      last_sclk = vif.sclk;
      edges++;
      lead = edges[0];                               // odd edges are leading

      if (cfg.cpha && lead) begin                    // CPHA = 1: launch on leading
        drive_bit(w, bitpos);
        bitpos++;
      end else if (!cfg.cpha && !lead && edges != 2 * cfg.n_bits) begin
        drive_bit(w, bitpos);                        // CPHA = 0: launch on trailing
        bitpos++;
      end

      if (edges == 2 * cfg.n_bits) begin             // frame done, another may follow
        edges  = 0;
        bitpos = 0;
        next_word(w);
        if (!cfg.cpha) begin
          drive_bit(w, 0);
          bitpos = 1;
        end
      end
    end
  endtask

endclass
