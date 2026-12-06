module spi_fifo #(
    parameter int   WIDTH = 16,
    parameter int   FIFO_DEPTH = 16,
    localparam int  FAW = $clog2(FIFO_DEPTH)
) (
    input logic                 clk,
    input logic                 rst_n,
    input logic                 clr,
    input logic                 push,
    input logic                 pop,
    input logic [WIDTH-1:0]     data_in,
    output logic [WIDTH-1:0]    data_out,
    output logic                full,
    output logic                empty,
    output logic [FAW:0]        level
);
    logic

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            full <= 1'b0;
            empty <= 1'b1;
            level <= 0;
            data_in
        end else if (clr) begin
            
        end else begin
        
        end
    end

endmodule