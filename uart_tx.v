`timescale 1ns/1ps
module uart_tx #(
    parameter integer CLOCK_FREQ = 100_000_000,
    parameter integer BAUD = 115200
)(
    input  wire clk,
    input  wire rstn,
    input  wire tx_start,
    input  wire [7:0] tx_byte,
    output reg  tx_busy,
    output reg  tx_serial
);

    
    localparam integer BIT_TICKS = (CLOCK_FREQ + (BAUD/2)) / BAUD;

    reg [31:0] tick_cnt;
    reg [3:0]  bit_cnt;    
    reg [9:0]  shift_reg;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            tx_busy   <= 1'b0;
            tx_serial <= 1'b1; 
            tick_cnt  <= 32'd0;
            bit_cnt   <= 4'd0;
            shift_reg <= 10'b1111111111;
        end else begin
            if (!tx_busy) begin
                if (tx_start) begin
                    shift_reg <= {1'b1, tx_byte, 1'b0};
                    tx_busy   <= 1'b1;
                    tick_cnt  <= 32'd0;
                    bit_cnt   <= 4'd0;
                    tx_serial <= 1'b0;
                end else begin
                    tx_serial <= 1'b1;
                end
            end else begin
                if (tick_cnt + 1 >= BIT_TICKS) begin
                    tick_cnt <= 32'd0;
                    // Keep each bit on TX for exactly one full bit period.
                    // bit_cnt=0 is start bit, 1..8 are data bits, 9 is stop bit.
                    if (bit_cnt == 4'd9) begin
                        tx_busy <= 1'b0;
                        tx_serial <= 1'b1;
                    end else begin
                        bit_cnt  <= bit_cnt + 1;
                        tx_serial <= shift_reg[1];
                        shift_reg <= {1'b1, shift_reg[9:1]};
                    end
                end else begin
                    tick_cnt <= tick_cnt + 1;
                end
            end
        end
    end

endmodule