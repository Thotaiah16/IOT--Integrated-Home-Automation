`timescale 1ns/1ps
// DS18B20 1-Wire Temperature Sensor Reader
// Simple 1-Wire master for DS18B20 with periodic temperature sampling
// Outputs temperature in Celsius

module ds18b20_reader #(
    parameter integer CLOCK_FREQ = 100_000_000,
    parameter integer SAMPLE_PERIOD_MS = 2000
)(
    input  wire clk,
    input  wire rstn,
    inout  wire ds18b20_io,       // 1-Wire data line (open-drain)
    output reg  [7:0] temperature_c,
    output reg  data_valid
);

    // Timing parameters for 1-Wire protocol at 100MHz
    localparam integer US_TICKS = CLOCK_FREQ / 1_000_000;
    localparam integer RESET_LOW_TICKS = 480 * US_TICKS;      // 480us reset pulse
    localparam integer RESET_WAIT_TICKS = 540 * US_TICKS;     // 540us total reset time
    localparam integer READ_SLOT_TICKS = 60 * US_TICKS;       // 60us per bit slot
    localparam integer SAMPLE_TICKS = (CLOCK_FREQ / 1000) * SAMPLE_PERIOD_MS;

    reg [3:0] state;
    reg [3:0] next_state;
    reg [31:0] timer;
    reg [31:0] sample_timer;
    reg [7:0] temp_out;
    reg [7:0] temp_in;
    reg [2:0] bit_count;
    reg io_drive;
    
    // Open-drain output
    assign ds18b20_io = io_drive ? 1'bz : 1'b0;

    // State machine
    localparam IDLE           = 4'd0;
    localparam RESET_START    = 4'd1;
    localparam RESET_WAIT_PUL = 4'd2;
    localparam SEND_SKIP_ROM  = 4'd3;
    localparam SEND_READ_CMD  = 4'd4;
    localparam READ_TEMP_LSB  = 4'd5;
    localparam READ_TEMP_MSB  = 4'd6;
    localparam DONE_READ      = 4'd7;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            state <= IDLE;
            timer <= 32'd0;
            sample_timer <= 32'd0;
            temperature_c <= 8'd25;  // Default 25°C
            data_valid <= 1'b0;
            io_drive <= 1'b1;
            temp_out <= 8'd0;
            bit_count <= 3'd0;
        end else begin
            sample_timer <= sample_timer + 1;
            timer <= timer + 1;
            
            case (state)
                IDLE: begin
                    io_drive <= 1'b1;
                    data_valid <= 1'b0;
                    
                    // Trigger read every SAMPLE_PERIOD_MS
                    if (sample_timer >= SAMPLE_TICKS) begin
                        sample_timer <= 32'd0;
                        state <= RESET_START;
                        timer <= 32'd0;
                    end
                end

                RESET_START: begin
                    // Pull bus LOW for reset
                    io_drive <= 1'b0;
                    if (timer >= RESET_LOW_TICKS) begin
                        state <= RESET_WAIT_PUL;
                        timer <= 32'd0;
                    end
                end

                RESET_WAIT_PUL: begin
                    // Release bus and wait for presence pulse
                    io_drive <= 1'b1;
                    if (timer >= RESET_WAIT_TICKS) begin
                        state <= SEND_SKIP_ROM;
                        timer <= 32'd0;
                        temp_out <= 8'hCC;  // SKIP_ROM command
                        bit_count <= 3'd0;
                    end
                end

                SEND_SKIP_ROM: begin
                    // Send SKIP_ROM (0xCC) command, LSB first
                    if (bit_count < 8) begin
                        if (timer < (READ_SLOT_TICKS / 2)) begin
                            // Drive LOW if bit is 0
                            io_drive <= ~temp_out[bit_count];
                        end else begin
                            // Release at midpoint
                            io_drive <= 1'b1;
                        end

                        if (timer >= READ_SLOT_TICKS) begin
                            timer <= 32'd0;
                            bit_count <= bit_count + 1;
                        end
                    end else begin
                        state <= SEND_READ_CMD;
                        timer <= 32'd0;
                        temp_out <= 8'hBE;  // READ_SCRATCHPAD command
                        bit_count <= 3'd0;
                    end
                end

                SEND_READ_CMD: begin
                    // Send READ_SCRATCHPAD (0xBE) command
                    if (bit_count < 8) begin
                        if (timer < (READ_SLOT_TICKS / 2)) begin
                            io_drive <= ~temp_out[bit_count];
                        end else begin
                            io_drive <= 1'b1;
                        end

                        if (timer >= READ_SLOT_TICKS) begin
                            timer <= 32'd0;
                            bit_count <= bit_count + 1;
                        end
                    end else begin
                        state <= READ_TEMP_LSB;
                        timer <= 32'd0;
                        temp_in <= 8'd0;
                        bit_count <= 3'd0;
                    end
                end

                READ_TEMP_LSB: begin
                    // Read LSB of temperature (byte 0)
                    io_drive <= 1'b1;  // Release for slave to respond
                    
                    if (timer >= (READ_SLOT_TICKS / 3)) begin
                        // Sample around 15us into slot
                        if (ds18b20_io == 1'b0) begin
                            temp_in[bit_count] <= 1'b0;
                        end else begin
                            temp_in[bit_count] <= 1'b1;
                        end
                    end

                    if (timer >= READ_SLOT_TICKS) begin
                        timer <= 32'd0;
                        if (bit_count < 7) begin
                            bit_count <= bit_count + 1;
                        end else begin
                            state <= READ_TEMP_MSB;
                            bit_count <= 3'd0;
                        end
                    end
                end

                READ_TEMP_MSB: begin
                    // Read MSB of temperature (byte 1 - integer part)
                    io_drive <= 1'b1;
                    
                    if (timer >= (READ_SLOT_TICKS / 3)) begin
                        if (ds18b20_io == 1'b0) begin
                            temperature_c[bit_count] <= 1'b0;
                        end else begin
                            temperature_c[bit_count] <= 1'b1;
                        end
                    end

                    if (timer >= READ_SLOT_TICKS) begin
                        timer <= 32'd0;
                        if (bit_count < 7) begin
                            bit_count <= bit_count + 1;
                        end else begin
                            state <= DONE_READ;
                        end
                    end
                end

                DONE_READ: begin
                    io_drive <= 1'b1;
                    data_valid <= 1'b1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
