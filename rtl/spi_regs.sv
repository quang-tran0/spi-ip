// =============================================================================
//  spi_regs - APB slave interface, register file and interrupt logic
//             (spec sections 3.3, 3.8, 3.9 and chapter 4)
//
//  APB3 completer, pready tied high (two-cycle access). Offsets >= 0x30 are
//  unmapped: pslverr in the access phase, writes ignored, reads return 0.
// =============================================================================
module spi_regs #(
    parameter  int FIFO_DEPTH = 8,
    parameter  int NUM_SS     = 4,
    localparam int FAW        = $clog2(FIFO_DEPTH)
) (
    input  logic              clk,
    input  logic              rst_n,

    // APB
    input  logic              psel,
    input  logic              penable,
    input  logic              pwrite,
    input  logic [7:0]        paddr,
    input  logic [31:0]       pwdata,
    output logic [31:0]       prdata,
    output logic              pready,
    output logic              pslverr,

    // configuration outputs
    output logic [3:0]        ctrl_dfs,
    output logic              ctrl_cpha,
    output logic              ctrl_cpol,
    output logic              ctrl_lsbf,
    output logic              ctrl_tmod,
    output logic              ctrl_loop,
    output logic              ctrl_ass,
    output logic              enable_en,
    output logic [15:0]       baud_div,
    output logic [NUM_SS-1:0] ss_sel,
    output logic              fifo_clr,

    // TX FIFO
    output logic              tx_push,
    output logic [15:0]       tx_wdata,
    input  logic              tx_full,
    input  logic              tx_empty,
    input  logic [FAW:0]      tx_level,

    // RX FIFO
    output logic              rx_pop,
    input  logic [15:0]       rx_rdata,
    input  logic              rx_full,
    input  logic              rx_empty,
    input  logic [FAW:0]      rx_level,
    input  logic              rx_push,        // from shift engine, for RXO

    // status / interrupt
    input  logic              busy,
    output logic              intr_o
);

    // register offsets
    localparam logic [7:0] CTRL_OFF   = 8'h00;
    localparam logic [7:0] ENABLE_OFF = 8'h04;
    localparam logic [7:0] BAUD_OFF   = 8'h08;
    localparam logic [7:0] SS_OFF     = 8'h0C;
    localparam logic [7:0] FTL_OFF    = 8'h10;
    localparam logic [7:0] FLR_OFF    = 8'h14;
    localparam logic [7:0] STATUS_OFF = 8'h18;
    localparam logic [7:0] IMR_OFF    = 8'h1C;
    localparam logic [7:0] ISR_OFF    = 8'h20;
    localparam logic [7:0] RISR_OFF   = 8'h24;
    localparam logic [7:0] ICR_OFF    = 8'h28;
    localparam logic [7:0] DR_OFF     = 8'h2C;

    // APB decoding
    logic [5:0] word;
    logic       mapped, access, wr, rd;
    assign word    = paddr[7:2];
    assign mapped  = (word <= DR_OFF[7:2]);
    assign access  = psel && penable;
    assign wr      = access &&  pwrite && mapped;
    assign rd      = access && !pwrite && mapped;
    assign pready  = 1'b1;
    assign pslverr = access && !mapped;

    logic wr_ctrl, wr_enable, wr_baud, wr_ss, wr_ftl, wr_imr, wr_icr, wr_dr, rd_dr;
    assign wr_ctrl   = wr && (word == CTRL_OFF[7:2]);
    assign wr_enable = wr && (word == ENABLE_OFF[7:2]);
    assign wr_baud   = wr && (word == BAUD_OFF[7:2]);
    assign wr_ss     = wr && (word == SS_OFF[7:2]);
    assign wr_ftl    = wr && (word == FTL_OFF[7:2]);
    assign wr_imr    = wr && (word == IMR_OFF[7:2]);
    assign wr_icr    = wr && (word == ICR_OFF[7:2]);
    assign wr_dr     = wr && (word == DR_OFF[7:2]);
    assign rd_dr     = rd && (word == DR_OFF[7:2]);

    // registers
    logic [FAW-1:0] ftl_tft, ftl_rft;
    logic [4:0]     imr;
    logic           risr_txo, risr_rxu, risr_rxo;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl_dfs  <= 4'd7;
            ctrl_cpha <= 1'b0;
            ctrl_cpol <= 1'b0;
            ctrl_lsbf <= 1'b0;
            ctrl_tmod <= 1'b0;
            ctrl_loop <= 1'b0;
            ctrl_ass  <= 1'b1;
            enable_en <= 1'b0;
            baud_div  <= '0;
            ss_sel    <= '0;
            ftl_tft   <= '0;
            ftl_rft   <= '0;
            imr       <= '0;
        end else begin
            // CTRL and BAUD are writable only while ENABLE.EN = 0
            if (wr_ctrl && !enable_en)
                {ctrl_ass, ctrl_loop, ctrl_tmod, ctrl_lsbf, ctrl_cpol, ctrl_cpha, ctrl_dfs} <= pwdata[9:0];
            if (wr_enable) enable_en <= pwdata[0];
            if (wr_baud && !enable_en) baud_div  <= pwdata[15:0];
            if (wr_ss) ss_sel <= pwdata[NUM_SS-1:0];
            if (wr_ftl) begin
                ftl_tft <= pwdata[FAW-1:0];
                ftl_rft <= pwdata[16 +: FAW];
            end
            if (wr_imr) imr<= pwdata[4:0];
        end
    end

    assign fifo_clr = wr_enable && !pwdata[0];

    // FIFO access
    assign tx_push  = wr_dr;
    assign tx_wdata = pwdata[15:0];
    assign rx_pop   = rd_dr;

    // interrupts
    logic txo_set, rxu_set, rxo_set;
    assign txo_set = wr_dr   && tx_full;
    assign rxu_set = rd_dr   && rx_empty;
    assign rxo_set = rx_push && rx_full;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            risr_txo <= 1'b0;
            risr_rxu <= 1'b0;
            risr_rxo <= 1'b0;
        end else begin
            risr_txo <= txo_set | (risr_txo & ~(wr_icr & pwdata[1]));
            risr_rxu <= rxu_set | (risr_rxu & ~(wr_icr & pwdata[2]));
            risr_rxo <= rxo_set | (risr_rxo & ~(wr_icr & pwdata[3]));
        end
    end

    logic       risr_txe, risr_rxf;
    logic [4:0] risr, isr;
    assign risr_txe = enable_en && (tx_level <= {1'b0, ftl_tft});
    assign risr_rxf = (rx_level > {1'b0, ftl_rft});
    assign risr     = {risr_rxf, risr_rxo, risr_rxu, risr_txo, risr_txe};
    assign isr      = risr & imr;
    assign intr_o   = |isr;

    // read mux
    always_comb begin
        prdata = '0;
        if (rd) begin
            case (word)
                CTRL_OFF[7:2]:   prdata[9:0]  = {ctrl_ass, ctrl_loop, ctrl_tmod, ctrl_lsbf,
                                            ctrl_cpol, ctrl_cpha, ctrl_dfs};
                ENABLE_OFF[7:2]: prdata[0]    = enable_en;
                BAUD_OFF[7:2]:   prdata[15:0] = baud_div;
                SS_OFF[7:2]:     prdata[NUM_SS-1:0] = ss_sel;
                FTL_OFF[7:2]: begin
                            prdata[FAW-1:0]     = ftl_tft;
                            prdata[16 +: FAW]   = ftl_rft;
                        end
                FLR_OFF[7:2]: begin
                            prdata[FAW:0]       = tx_level;
                            prdata[16 +: FAW+1] = rx_level;
                        end
                STATUS_OFF[7:2]: prdata[4:0]  = {rx_full, !rx_empty, tx_empty, !tx_full, busy};
                IMR_OFF[7:2]:    prdata[4:0]  = imr;
                ISR_OFF[7:2]:    prdata[4:0]  = isr;
                RISR_OFF[7:2]:   prdata[4:0]  = risr;
                DR_OFF[7:2]:     prdata[15:0] = rx_empty ? 16'h0 : rx_rdata;
                default:         prdata       = '0;          // ICR is write-only
            endcase
        end
    end
endmodule
