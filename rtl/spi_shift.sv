// =============================================================================
//  spi_shift - shift engine (spec sections 3.5 and 3.6)
//
//  State machine IDLE -> ACTIVE -> HOLD -> TURN -> IDLE (spec fig. 3.5).
//  A frame is 2N half-periods; half-period k ends with a tick and an SCLK edge.
//    k even = leading edge, k odd = trailing edge.
//    CPHA = 0: sample on leading edges, launch on trailing edges; the first
//              bit is placed on MOSI when the frame starts.
//    CPHA = 1: launch on leading edges, sample on trailing edges.
//  The received frame is pushed into the RX FIFO one cycle after the last
//  sampling edge (skipped when CTRL.TMOD = 1).
// =============================================================================
module spi_shift #(
  parameter int NUM_SS = 4
) (
  input  logic              clk,
  input  logic              rst_n,

  // configuration (CTRL, ENABLE, SS)
  input  logic              enable_en,
  input  logic [3:0]        ctrl_dfs,
  input  logic              ctrl_cpha,
  input  logic              ctrl_cpol,
  input  logic              ctrl_lsbf,
  input  logic              ctrl_tmod,
  input  logic              ctrl_loop,
  input  logic              ctrl_ass,
  input  logic [NUM_SS-1:0] ss_sel,

  // SCLK generator
  output logic              baud_en,
  input  logic              tick,

  // TX FIFO
  input  logic              tx_empty,
  input  logic [15:0]       tx_data,
  output logic              tx_pop,

  // RX FIFO
  output logic              rx_push,
  output logic [15:0]       rx_data,

  // status
  output logic              busy,           // STATUS.BUSY

  // SPI pins
  output logic              sclk_o,
  output logic              mosi_o,
  output logic [NUM_SS-1:0] ss_n_o,
  input  logic              miso_i
);

  typedef enum logic [1:0] {IDLE, ACTIVE, HOLD, TURN} state_t;
  state_t state, state_nx;

  // ------------------------------------------------------------ frame size ---
  // N = DFS + 1; DFS values 0..2 behave as 3 (4-bit frames).
  logic [3:0] n_m1;                          // N - 1
  logic [4:0] last_half;                     // 2N - 1
  assign n_m1      = (ctrl_dfs < 4'd3) ? 4'd3 : ctrl_dfs;
  assign last_half = {n_m1, 1'b1};

  logic [4:0] half_cnt;                      // current half-period k

  // ---------------------------------------------------------------- events ---
  logic in_active, sample_evt, launch_evt, frame_end, last_sample;
  assign in_active   = (state == ACTIVE) && tick;
  assign sample_evt  = in_active && (ctrl_cpha ?  half_cnt[0] : !half_cnt[0]);
  assign launch_evt  = in_active && (ctrl_cpha ? !half_cnt[0]
                                               : (half_cnt[0] && half_cnt != last_half));
  assign frame_end   = in_active && (half_cnt == last_half);
  assign last_sample = sample_evt &&
                       (half_cnt == (ctrl_cpha ? last_half : last_half - 5'd1));

  logic start, next_frame;
  assign start      = (state == IDLE) && enable_en && !tx_empty;
  assign next_frame = frame_end && enable_en && !tx_empty;
  assign tx_pop     = start || next_frame;

  // -------------------------------------------------------------- datapath ---
  logic [15:0] tx_sh, rx_sh;
  logic        sclk_q, mosi_q;

  // next bit to send and shift register after sending it
  logic        tx_bit, ld_bit;
  logic [15:0] tx_shifted, ld_shifted;
  assign tx_bit     = ctrl_lsbf ? tx_sh[0]   : tx_sh[n_m1];
  assign tx_shifted = ctrl_lsbf ? tx_sh >> 1 : tx_sh << 1;
  assign ld_bit     = ctrl_lsbf ? tx_data[0]   : tx_data[n_m1];
  assign ld_shifted = ctrl_lsbf ? tx_data >> 1 : tx_data << 1;

  // receive: in loopback the input is the transmitted bit
  logic        rx_in;
  logic [15:0] rx_next;
  assign rx_in   = ctrl_loop ? mosi_q : miso_i;
  assign rx_next = ctrl_lsbf ? ((rx_sh >> 1) | (16'(rx_in) << n_m1))
                             : {rx_sh[14:0], rx_in};

  // ---------------------------------------------------------- state machine ---
  always_comb begin
    state_nx = state;
    if (!enable_en) begin
      state_nx = IDLE;                       // disable aborts immediately
    end else begin
      case (state)
        IDLE:    if (!tx_empty)             state_nx = ACTIVE;
        ACTIVE:  if (frame_end && tx_empty) state_nx = HOLD;
        HOLD:    if (tick)                  state_nx = TURN;
        TURN:    if (tick)                  state_nx = IDLE;
        default:                            state_nx = IDLE;
      endcase
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state    <= IDLE;
      half_cnt <= '0;
      tx_sh    <= '0;
      rx_sh    <= '0;
      sclk_q   <= 1'b0;
      mosi_q   <= 1'b0;
      rx_push  <= 1'b0;
      rx_data  <= '0;
      ss_n_o   <= '1;
    end else begin
      state   <= state_nx;
      rx_push <= 1'b0;

      if (!enable_en) begin
        half_cnt <= '0;
        sclk_q   <= ctrl_cpol;
        mosi_q   <= 1'b0;
      end else begin
        case (state)
          IDLE: begin
            sclk_q   <= ctrl_cpol;
            mosi_q   <= 1'b0;
            half_cnt <= '0;
            if (start) begin
              tx_sh  <= ctrl_cpha ? tx_data : ld_shifted;
              if (!ctrl_cpha) mosi_q <= ld_bit;   // CPHA = 0: first bit now
              rx_sh  <= '0;
            end
          end

          ACTIVE: if (tick) begin
            sclk_q <= ~sclk_q;
            if (sample_evt)  rx_sh <= rx_next;
            if (last_sample) begin
              rx_push <= !ctrl_tmod;
              rx_data <= rx_next;
            end
            if (frame_end) begin
              half_cnt <= '0;
              if (next_frame) begin                 // back-to-back frame
                tx_sh <= ctrl_cpha ? tx_data : ld_shifted;
                if (!ctrl_cpha) mosi_q <= ld_bit;
                rx_sh <= '0;
              end
            end else begin
              half_cnt <= half_cnt + 1'b1;
              if (launch_evt) begin
                mosi_q <= tx_bit;
                tx_sh  <= tx_shifted;
              end
            end
          end

          HOLD: sclk_q <= ctrl_cpol;                // MOSI keeps the last bit

          TURN: begin
            sclk_q <= ctrl_cpol;
            mosi_q <= 1'b0;
          end

          default: ;
        endcase
      end

      // slave selects, registered from the next state (spec section 3.6.3)
      if (ctrl_ass)
        ss_n_o <= ~(ss_sel & {NUM_SS{(state_nx == ACTIVE) || (state_nx == HOLD)}});
      else
        ss_n_o <= ~(ss_sel & {NUM_SS{enable_en}});
    end
  end

  assign baud_en = (state != IDLE);
  assign busy    = (state != IDLE);
  assign sclk_o  = sclk_q;
  assign mosi_o  = mosi_q;

endmodule
