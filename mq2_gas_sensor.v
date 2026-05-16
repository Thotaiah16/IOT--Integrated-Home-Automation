`timescale 1ns/1ps
// MQ2 Gas Sensor - Synchronizer and debounce filter with ACTIVE_LOW support
// Most MQ2 modules output: DO=0 (smoke detected), DO=1 (clear air)

module mq2_gas_sensor #(
    parameter MQ2_ACTIVE_LOW = 1'b1,
    parameter integer STABLE_TICKS = 500_000
)(
    input  wire clk,
    input  wire rstn,
    input  wire mq2_raw,
    output reg  gas_detected
);

    // Input synchronizer (2-stage for metastability protection)
    reg mq2_sync1;
    reg mq2_sync2;
    reg [31:0] stable_cnt;

    wire mq2_active;

    assign mq2_active = (MQ2_ACTIVE_LOW) ? ~mq2_sync2 : mq2_sync2;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            mq2_sync1    <= 1'b0;
            mq2_sync2    <= 1'b0;
            stable_cnt   <= 32'd0;
            gas_detected <= 1'b0;
        end
        else begin
            // Synchronize input (2 flip-flops to avoid metastability)
            mq2_sync1 <= mq2_raw;
            mq2_sync2 <= mq2_sync1;

            // Accept a change only after it has stayed stable long enough.
            if (mq2_active == gas_detected) begin
                stable_cnt <= 32'd0;
            end else if (STABLE_TICKS <= 1 || stable_cnt + 1 >= STABLE_TICKS) begin
                gas_detected <= mq2_active;
                stable_cnt <= 32'd0;
            end else begin
                stable_cnt <= stable_cnt + 1'b1;
            end
        end
    end

endmodule
