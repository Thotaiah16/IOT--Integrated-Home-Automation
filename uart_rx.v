`timescale 1ns/1ps
module uart_rx #(
    parameter integer CLOCK_FREQ = 100_000_000,
    parameter integer BAUD = 115200
)(
    input  wire clk,
    input  wire rstn,
    input  wire rx_serial,
    output reg  [7:0] rx_byte,
    output reg  rx_valid,
    output reg  rx_busy
);

    localparam integer BIT_TICKS = (CLOCK_FREQ + (BAUD/2)) / BAUD;
    localparam integer HALF_BIT = BIT_TICKS / 2;

    reg [31:0] tick_cnt;
    reg [3:0]  bit_cnt;
    reg [7:0]  data_shift;
    reg        first_sample;
    reg        stop_sample;
    reg rx_sync1, rx_sync2;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
        end else begin
            rx_sync1 <= rx_serial;
            rx_sync2 <= rx_sync1;
        end
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            tick_cnt <= 32'd0;
            bit_cnt <= 4'd0;
            data_shift <= 8'd0;
            first_sample <= 1'b0;
            stop_sample <= 1'b0;
            rx_byte <= 8'd0;
            rx_valid <= 1'b0;
            rx_busy <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            if (!rx_busy) begin
                // Look for start bit (falling edge on rx_sync2)
                if (!rx_sync2) begin
                    rx_busy <= 1'b1;
                    tick_cnt <= 32'd0;
                    bit_cnt <= 4'd0;
                    data_shift <= 8'd0;
                    first_sample <= 1'b1;
                    stop_sample <= 1'b0;
                end
            end else begin
                // First data sample is 1.5 bit times after detecting the start edge
                if (first_sample) begin
                    if (tick_cnt + 1 >= (BIT_TICKS + HALF_BIT)) begin
                        tick_cnt <= 32'd0;
                        first_sample <= 1'b0;

                        // Sample data bit 0 at the center
                        data_shift <= {rx_sync2, data_shift[7:1]};
                        bit_cnt <= 4'd1;
                    end else begin
                        tick_cnt <= tick_cnt + 1;
                    end
                end else if (stop_sample) begin
                    // Stay busy through the stop bit so the low MSB of an ASCII
                    // byte cannot be misdetected as the next start bit.
                    if (tick_cnt + 1 >= BIT_TICKS) begin
                        tick_cnt <= 32'd0;
                        stop_sample <= 1'b0;
                        rx_busy <= 1'b0;
                    end else begin
                        tick_cnt <= tick_cnt + 1;
                    end
                end else begin
                    // Sample remaining bits every 1 bit time
                    if (tick_cnt + 1 >= BIT_TICKS) begin
                        tick_cnt <= 32'd0;

                        // bit_cnt counts how many data bits have been sampled so far.
                        // After sampling bit 0 (first_sample), bit_cnt=1.
                        // Finish when sampling bit 7 (bit_cnt==7 before increment).
                        if (bit_cnt == 4'd7) begin
                            // Sample final data bit and then wait through stop bit.
                            rx_byte <= {rx_sync2, data_shift[7:1]};
                            rx_valid <= 1'b1;
                            stop_sample <= 1'b1;
                            bit_cnt <= 4'd0;
                        end else begin
                            data_shift <= {rx_sync2, data_shift[7:1]};
                            bit_cnt <= bit_cnt + 1;
                        end
                    end else begin
                        tick_cnt <= tick_cnt + 1;
                    end
                end
            end
        end
    end

endmodule
