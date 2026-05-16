`timescale 1ns/1ps
// Simplified version - removed complex DS18B20 1-Wire protocol
// Just use fixed temperature value for now

module pc_gateway_mode_7seg_top #(
    parameter integer CLOCK_FREQ = 100_000_000,
    parameter integer BAUD       = 115200,
    parameter integer LED_WIDTH  = 5,
    parameter integer HEARTBEAT_MS = 1000,
    parameter integer BUZZER_HZ = 2000,
    parameter LDR_ACTIVE_LOW = 1'b0,
    parameter IR_ACTIVE_LOW = 1'b0,
    // This flame sensor outputs HIGH when flame is detected.
    parameter FLAME_ACTIVE_LOW = 1'b0,
    parameter SEG_ACTIVE_LOW = 1,
    parameter AN_ACTIVE_LOW  = 1
)(
    input  wire clk,
    input  wire rstn,
    input  wire ldr_dark,
    input  wire ir_detect,
    input  wire auto_mode,
    input  wire manual_on,
    input  wire mq2_alarm,
    input  wire flame_alarm,
    inout  wire dht11_io,
    output wire [2:0] status_led,
    output wire uart_tx,
    input  wire uart_rx,
    output wire uart_tx_esp32,
    input  wire uart_rx_esp32,
    output wire [6:0] seg,
    output wire dp,
    output wire [3:0] an,
    output wire buzzer
);

    // ========== SIMPLIFIED TEMPERATURE (NO 1-WIRE PROTOCOL) ==========
    // Just use fixed values for testing
    reg [7:0] temp_c_reg = 8'd25;
    reg [3:0] temp_tens_reg = 4'd2;
    reg [3:0] temp_ones_reg = 4'd5;

    function [7:0] clamp_to_99;
        input [7:0] value;
        begin
            clamp_to_99 = (value > 8'd99) ? 8'd99 : value;
        end
    endfunction

    function [3:0] decimal_tens;
        input [7:0] value;
        begin
            if (value >= 8'd90)      decimal_tens = 4'd9;
            else if (value >= 8'd80) decimal_tens = 4'd8;
            else if (value >= 8'd70) decimal_tens = 4'd7;
            else if (value >= 8'd60) decimal_tens = 4'd6;
            else if (value >= 8'd50) decimal_tens = 4'd5;
            else if (value >= 8'd40) decimal_tens = 4'd4;
            else if (value >= 8'd30) decimal_tens = 4'd3;
            else if (value >= 8'd20) decimal_tens = 4'd2;
            else if (value >= 8'd10) decimal_tens = 4'd1;
            else                     decimal_tens = 4'd0;
        end
    endfunction

    function [3:0] decimal_ones;
        input [7:0] value;
        begin
            if (value >= 8'd90)      decimal_ones = value - 8'd90;
            else if (value >= 8'd80) decimal_ones = value - 8'd80;
            else if (value >= 8'd70) decimal_ones = value - 8'd70;
            else if (value >= 8'd60) decimal_ones = value - 8'd60;
            else if (value >= 8'd50) decimal_ones = value - 8'd50;
            else if (value >= 8'd40) decimal_ones = value - 8'd40;
            else if (value >= 8'd30) decimal_ones = value - 8'd30;
            else if (value >= 8'd20) decimal_ones = value - 8'd20;
            else if (value >= 8'd10) decimal_ones = value - 8'd10;
            else                     decimal_ones = value[3:0];
        end
    endfunction

    // ========== UART RX INSTANCES (Laptop + ESP32) ==========
    wire [7:0] rx_byte;
    wire rx_valid;
    wire rx_busy;

    wire [7:0] rx_byte_esp32;
    wire rx_valid_esp32;
    wire rx_busy_esp32;

    uart_rx #(
        .CLOCK_FREQ(CLOCK_FREQ),
        .BAUD(BAUD)
    ) uart_rx_inst (
        .clk(clk),
        .rstn(rstn),
        .rx_serial(uart_rx),
        .rx_byte(rx_byte),
        .rx_valid(rx_valid),
        .rx_busy(rx_busy)
    );

    uart_rx #(
        .CLOCK_FREQ(CLOCK_FREQ),
        .BAUD(BAUD)
    ) uart_rx_esp32_inst (
        .clk(clk),
        .rstn(rstn),
        .rx_serial(uart_rx_esp32),
        .rx_byte(rx_byte_esp32),
        .rx_valid(rx_valid_esp32),
        .rx_busy(rx_busy_esp32)
    );

    // Prefer ESP32 bytes if both arrive same cycle
    wire rx_valid_any = rx_valid_esp32 | rx_valid;
    wire [7:0] rx_byte_any = rx_valid_esp32 ? rx_byte_esp32 : rx_byte;

    // ========== COMMAND PARSER ==========
    reg manual_on_cmd;
    reg auto_mode_cmd;
    reg cmd_active;
    reg command_event_toggle;
    reg [31:0] command_seen_cnt;
    reg [7:0] cmd_buf [0:31];
    integer cmd_idx;
    integer i;

    wire manual_on_used = cmd_active ? manual_on_cmd : manual_on;
    wire auto_mode_used = cmd_active ? auto_mode_cmd : auto_mode;
    wire command_seen_active = (command_seen_cnt != 32'd0);
    localparam integer CMD_SEEN_TICKS = CLOCK_FREQ / 2;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            manual_on_cmd <= 1'b0;
            auto_mode_cmd <= 1'b0;
            cmd_active <= 1'b0;
            command_event_toggle <= 1'b0;
            command_seen_cnt <= 32'd0;
            cmd_idx <= 0;
            for (i = 0; i < 32; i = i + 1) cmd_buf[i] <= 8'd0;
        end else begin
            if (command_seen_cnt != 32'd0) begin
                command_seen_cnt <= command_seen_cnt - 1'b1;
            end

            if (rx_valid_any) begin
                if (rx_byte_any == 8'h0D || rx_byte_any == 8'h0A) begin
                    // End of line - parse command
                    if (cmd_idx > 0) begin
                        // Check for TOGGLE_LAMP
                        if (cmd_buf[0] == "T") begin
                            manual_on_cmd <= ~manual_on_cmd;
                            auto_mode_cmd <= 1'b0;
                            cmd_active <= 1'b1;
                            command_event_toggle <= ~command_event_toggle;
                            command_seen_cnt <= CMD_SEEN_TICKS;
                        end
                        // Check for LAMP:ON
                        else if (cmd_idx >= 7 && cmd_buf[0] == "L" && cmd_buf[1] == "A" && cmd_buf[2] == "M" && cmd_buf[3] == "P" && cmd_buf[4] == ":" && cmd_buf[5] == "O" && cmd_buf[6] == "N") begin
                            manual_on_cmd <= 1'b1;
                            auto_mode_cmd <= 1'b0;
                            cmd_active <= 1'b1;
                            command_event_toggle <= ~command_event_toggle;
                            command_seen_cnt <= CMD_SEEN_TICKS;
                        end
                        // Check for LAMP:OFF
                        else if (cmd_idx >= 8 && cmd_buf[0] == "L" && cmd_buf[1] == "A" && cmd_buf[2] == "M" && cmd_buf[3] == "P" && cmd_buf[4] == ":" && cmd_buf[5] == "O" && cmd_buf[6] == "F" && cmd_buf[7] == "F") begin
                            manual_on_cmd <= 1'b0;
                            auto_mode_cmd <= 1'b0;
                            cmd_active <= 1'b1;
                            command_event_toggle <= ~command_event_toggle;
                            command_seen_cnt <= CMD_SEEN_TICKS;
                        end
                        // Check for MODE:AUTO
                        else if (cmd_idx >= 9 && cmd_buf[0] == "M" && cmd_buf[1] == "O" && cmd_buf[2] == "D" && cmd_buf[3] == "E" && cmd_buf[4] == ":" && cmd_buf[5] == "A") begin
                            auto_mode_cmd <= 1'b1;
                            cmd_active <= 1'b1;
                            command_event_toggle <= ~command_event_toggle;
                            command_seen_cnt <= CMD_SEEN_TICKS;
                        end
                        // Check for MODE:MANUAL
                        else if (cmd_idx >= 11 && cmd_buf[0] == "M" && cmd_buf[1] == "O" && cmd_buf[2] == "D" && cmd_buf[3] == "E" && cmd_buf[4] == ":" && cmd_buf[5] == "M") begin
                            auto_mode_cmd <= 1'b0;
                            cmd_active <= 1'b1;
                            command_event_toggle <= ~command_event_toggle;
                            command_seen_cnt <= CMD_SEEN_TICKS;
                        end
                    end
                    cmd_idx <= 0;
                end else if (cmd_idx < 31) begin
                    cmd_buf[cmd_idx] <= rx_byte_any;
                    cmd_idx <= cmd_idx + 1;
                end
            end
        end
    end

    // ------------------------------------------------------------------------
    // light controller (user RTL) - must exist in project
    // ------------------------------------------------------------------------
    wire ldr_dark_used = (LDR_ACTIVE_LOW) ? ~ldr_dark : ldr_dark;
    wire ir_detect_used = (IR_ACTIVE_LOW) ? ~ir_detect : ir_detect;

    wire [LED_WIDTH-1:0] lamp_led_bus;

    light_controller #(.LED_WIDTH(LED_WIDTH)) lc_inst (
        .ldr_dark(ldr_dark_used),
        .ir_detect(ir_detect_used),
        .auto_mode(auto_mode_used),
        .manual_on(manual_on_used),
        .led(lamp_led_bus)
    );

    wire lamp = lamp_led_bus[0];

    // MQ-2 digital alarm filter
    wire mq2_detected;
    mq2_gas_sensor #(
        .MQ2_ACTIVE_LOW(1'b1)
    ) mq2_inst (
        .clk(clk),
        .rstn(rstn),
        .mq2_raw(mq2_alarm),
        .gas_detected(mq2_detected)
    );

    // Flame sensor digital alarm filter
    wire flame_detected;
    mq2_gas_sensor #(
        .MQ2_ACTIVE_LOW(FLAME_ACTIVE_LOW)
    ) flame_inst (
        .clk(clk),
        .rstn(rstn),
        .mq2_raw(flame_alarm),
        .gas_detected(flame_detected)
    );

    wire mq2_stable = mq2_detected;
    wire flame_stable = flame_detected;

    // Board LED map:
    // status_led[0] = lamp output, status_led[1] = MQ-2 gas alert,
    // status_led[2] = flame alert. The port is not named "led" so old
    // Basys3 XDC files cannot accidentally constrain led[3]/led[4].
    assign status_led[0] = lamp;
    assign status_led[1] = mq2_stable;
    assign status_led[2] = flame_stable;

    // Passive buzzer driver: output a tone only while gas is detected.
    localparam integer BUZZER_HALF_TICKS = CLOCK_FREQ / (BUZZER_HZ * 2);
    reg [31:0] buzzer_cnt;
    reg buzzer_tone;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            buzzer_cnt <= 32'd0;
            buzzer_tone <= 1'b0;
        end else if (!mq2_stable) begin
            buzzer_cnt <= 32'd0;
            buzzer_tone <= 1'b0;
        end else if (buzzer_cnt + 1 >= BUZZER_HALF_TICKS) begin
            buzzer_cnt <= 32'd0;
            buzzer_tone <= ~buzzer_tone;
        end else begin
            buzzer_cnt <= buzzer_cnt + 1'b1;
        end
    end

    assign buzzer = mq2_stable ? buzzer_tone : 1'b0;

    // ========== DUAL UART TX INSTANCES ==========
    // Both UARTs send the SAME data simultaneously (one to Laptop, one to ESP32)
    
    reg  tx_start;
    reg  [7:0] tx_byte;
    wire tx_busy;
    wire tx_busy_esp32;

    // UART TX to Laptop (A18 - FTDI)
    uart_tx #(
        .CLOCK_FREQ(CLOCK_FREQ),
        .BAUD(BAUD)
    ) uart_tx_laptop (
        .clk(clk),
        .rstn(rstn),
        .tx_start(tx_start),
        .tx_byte(tx_byte),
        .tx_busy(tx_busy),
        .tx_serial(uart_tx)
    );

    // UART TX to ESP32 (B16 - Pmod JB Pin 3)
    uart_tx #(
        .CLOCK_FREQ(CLOCK_FREQ),
        .BAUD(BAUD)
    ) uart_tx_esp32_inst (
        .clk(clk),
        .rstn(rstn),
        .tx_start(tx_start),
        .tx_byte(tx_byte),
        .tx_busy(tx_busy_esp32),
        .tx_serial(uart_tx_esp32)
    );

    // Combined tx_busy signal (either UART busy = overall busy)
    wire tx_busy_combined = tx_busy | tx_busy_esp32;

    // ------------------------------------------------------------------------
    // Message send logic (heartbeat + change). Keeps continuous readings.
    // Sends to BOTH UARTs simultaneously via dual UART TX instances
    // ------------------------------------------------------------------------
    localparam integer HB_TICKS = (CLOCK_FREQ/1000) * HEARTBEAT_MS;

    reg [31:0] hb_cnt;
    reg prev_lamp;
    reg prev_mode;
    reg prev_alarm;
    reg prev_flame;
    reg prev_command_event;
    reg heartbeat_tick;

    reg [7:0] msg_buf [0:127];
    integer msg_len;
    integer msg_idx;
    reg sending;
    reg pending_command_send;
    integer tmp_i;
    wire command_update_tick = (command_event_toggle != prev_command_event);

    task append_common_suffix;
        input mode_bit;
        input lamp_bit;
        input flame_bit;
        integer li;
        begin
            li = msg_len;
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "M"; li = li + 1;
            msg_buf[li] = "O"; li = li + 1;
            msg_buf[li] = "D"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            if (mode_bit) begin
                msg_buf[li] = "A"; li = li + 1;
                msg_buf[li] = "U"; li = li + 1;
                msg_buf[li] = "T"; li = li + 1;
                msg_buf[li] = "O"; li = li + 1;
            end else begin
                msg_buf[li] = "M"; li = li + 1;
                msg_buf[li] = "A"; li = li + 1;
                msg_buf[li] = "N"; li = li + 1;
                msg_buf[li] = "U"; li = li + 1;
                msg_buf[li] = "A"; li = li + 1;
                msg_buf[li] = "L"; li = li + 1;
            end
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "L"; li = li + 1;
            msg_buf[li] = "A"; li = li + 1;
            msg_buf[li] = "M"; li = li + 1;
            msg_buf[li] = "P"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            if (lamp_bit) begin
                msg_buf[li] = "O"; li = li + 1;
                msg_buf[li] = "N"; li = li + 1;
            end else begin
                msg_buf[li] = "O"; li = li + 1;
                msg_buf[li] = "F"; li = li + 1;
                msg_buf[li] = "F"; li = li + 1;
            end
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "L"; li = li + 1;
            msg_buf[li] = "D"; li = li + 1;
            msg_buf[li] = "R"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_buf[li] = (ldr_dark_used) ? "1" : "0"; li = li + 1;
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "I"; li = li + 1;
            msg_buf[li] = "R"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_buf[li] = (ir_detect_used) ? "1" : "0"; li = li + 1;

            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "F"; li = li + 1;
            msg_buf[li] = "L"; li = li + 1;
            msg_buf[li] = "A"; li = li + 1;
            msg_buf[li] = "M"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_buf[li] = (flame_bit) ? "1" : "0"; li = li + 1;
            
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "G"; li = li + 1;
            msg_buf[li] = "A"; li = li + 1;
            msg_buf[li] = "S"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_buf[li] = (mq2_stable) ? "1" : "0"; li = li + 1;

            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "T"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = "M"; li = li + 1;
            msg_buf[li] = "P"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_buf[li] = "0" + temp_tens_reg; li = li + 1;
            msg_buf[li] = "0" + temp_ones_reg; li = li + 1;

            msg_buf[li] = 8'h0D; li = li + 1;
            msg_buf[li] = 8'h0A; li = li + 1;
            msg_len = li;
        end
    endtask

    task build_alert_message;
        integer li;
        begin
            li = 0;
            msg_buf[li] = "G"; li = li + 1;
            msg_buf[li] = "A"; li = li + 1;
            msg_buf[li] = "S"; li = li + 1;
            msg_buf[li] = "/"; li = li + 1;
            msg_buf[li] = "S"; li = li + 1;
            msg_buf[li] = "M"; li = li + 1;
            msg_buf[li] = "O"; li = li + 1;
            msg_buf[li] = "K"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = " "; li = li + 1;
            msg_buf[li] = "D"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = "T"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = "C"; li = li + 1;
            msg_buf[li] = "T"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = "D"; li = li + 1;
            msg_len = li;
            append_common_suffix(auto_mode_used, lamp, flame_detected);
        end
    endtask

    task build_message;
        input mode_bit;
        input lamp_bit;
        input flame_bit;
        integer li;
        begin
            li = 0;
            msg_buf[li] = "S"; li = li + 1;
            msg_buf[li] = "T"; li = li + 1;
            msg_buf[li] = "A"; li = li + 1;
            msg_buf[li] = "T"; li = li + 1;
            msg_buf[li] = "E"; li = li + 1;
            msg_buf[li] = ":"; li = li + 1;
            msg_len = li;
            append_common_suffix(mode_bit, lamp_bit, flame_bit);
        end
    endtask

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            hb_cnt <= 32'd0;
            prev_lamp <= 1'b0;
            prev_mode <= 1'b0;
            prev_alarm <= 1'b0;
            prev_flame <= 1'b0;
            prev_command_event <= 1'b0;
            heartbeat_tick <= 1'b0;
            tx_start <= 1'b0;
            tx_byte <= 8'd0;
            msg_len <= 0;
            msg_idx <= 0;
            sending <= 1'b0;
            pending_command_send <= 1'b0;
        end else begin
            heartbeat_tick <= (hb_cnt + 1 >= HB_TICKS);
            if (hb_cnt + 1 >= HB_TICKS) hb_cnt <= 32'd0; else hb_cnt <= hb_cnt + 1;

            if (command_update_tick && (sending || tx_busy_combined)) begin
                pending_command_send <= 1'b1;
            end

            // Send once per second and immediately after a valid command.
            if (heartbeat_tick || command_update_tick || pending_command_send) begin
                if (!sending && !tx_busy_combined) begin
                    if (mq2_stable) begin
                        build_alert_message();
                    end else begin
                        build_message(auto_mode_used, lamp, flame_stable);
                    end
                    msg_idx <= 0;
                    sending <= 1'b1;
                    pending_command_send <= 1'b0;
                end
            end

            prev_alarm <= mq2_stable;
            prev_flame <= flame_stable;
            prev_lamp <= lamp;
            prev_mode <= auto_mode_used;
            prev_command_event <= command_event_toggle;

            if (sending) begin
                if (!tx_busy_combined && !tx_start) begin
                    if (msg_idx < msg_len) begin
                        tx_byte <= msg_buf[msg_idx];
                        tx_start <= 1'b1;
                        msg_idx <= msg_idx + 1;
                    end else begin
                        sending <= 1'b0;
                        tx_start <= 1'b0;
                    end
                end else begin
                    tx_start <= 1'b0;
                end
            end else begin
                tx_start <= 1'b0;
            end
        end
    end

    // ------------------------------------------------------------------------
    // Basys3 4-digit seven-seg driver
    // - common-anode display: enabled anode is LOW, lit cathode segment is LOW
    // - shows " ON" when the lamp is on, and "OFF" when the lamp is off
    // - seg[6]=a, seg[5]=b, ... seg[0]=g
    // ------------------------------------------------------------------------

    reg [16:0] refresh_cnt;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) refresh_cnt <= 17'd0;
        else refresh_cnt <= refresh_cnt + 1'b1;
    end

    wire [1:0] digit_sel = refresh_cnt[16:15];

    reg [6:0] seg_pattern;
    reg [3:0] an_drive;

    function [6:0] seven_seg_char;
        input [7:0] ch;
        begin
            case (ch)
                "O": seven_seg_char = 7'b1111110; // O/0
                "F": seven_seg_char = 7'b1000111; // F
                "n": seven_seg_char = 7'b0010101; // lower-case n
                default: seven_seg_char = 7'b0000000; // blank
            endcase
        end
    endfunction

    always @(*) begin
        // defaults: all digits off, all segments off
        seg_pattern = 7'b0000000;
        an_drive = 4'b1111;

        if (lamp) begin
            // Display "  On" on the two right digits.
            case (digit_sel)
                2'd0: begin an_drive = 4'b1110; seg_pattern = seven_seg_char("n"); end
                2'd1: begin an_drive = 4'b1101; seg_pattern = seven_seg_char("O"); end
                default: begin an_drive = 4'b1111; seg_pattern = seven_seg_char(" "); end
            endcase
        end else begin
            // Display " OFF" on the three right digits.
            case (digit_sel)
                2'd0: begin an_drive = 4'b1110; seg_pattern = seven_seg_char("F"); end
                2'd1: begin an_drive = 4'b1101; seg_pattern = seven_seg_char("F"); end
                2'd2: begin an_drive = 4'b1011; seg_pattern = seven_seg_char("O"); end
                default: begin an_drive = 4'b1111; seg_pattern = seven_seg_char(" "); end
            endcase
        end
    end

    // apply polarity settings
    wire [6:0] seg_out = (SEG_ACTIVE_LOW) ? ~seg_pattern : seg_pattern;
    wire [3:0] an_out  = (AN_ACTIVE_LOW)  ? an_drive      : ~an_drive;

    assign seg = seg_out;
    assign dp  = (SEG_ACTIVE_LOW) ? ~command_seen_active : command_seen_active;
    assign an  = an_out;

endmodule
