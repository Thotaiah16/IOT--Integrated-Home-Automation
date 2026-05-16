`timescale 1ns/1ps
// MQ-2 analog reader for Basys3 JXADC.
//
// Basys3 mapping from the Digilent XADC example:
// - J3  -> vauxp6
// - K3  -> vauxn6
//
// The XADC primitive below is patterned after the Digilent Basys3 XADC demo.
// It continuously samples the auxiliary channels and exposes the 12-bit value.

module mq2_xadc_reader #(
    parameter [11:0] THRESHOLD = 12'd2200
)(
    input  wire clk,
    input  wire rstn,
    input  wire vauxp6,
    input  wire vauxn6,
    output reg  [11:0] adc_value,
    output reg  gas_detected
);

    wire [15:0] do_out;
    wire [4:0] channel_out;
    wire drdy_out;
    wire eoc_out;
    wire eos_out;
    wire busy_out;
    wire enable;
    wire [6:0] daddr_in = 7'd0;
    wire den_in;
    wire [15:0] di_in = 16'd0;
    wire dwe_in = 1'b0;
    wire [6:0] muxaddr_unused;
    wire alarm_unused;
    wire vp_in = 1'b0;
    wire vn_in = 1'b0;

    wire [15:0] aux_channel_p;
    wire [15:0] aux_channel_n;

    assign aux_channel_p = 16'b0000_0000_0100_0000;
    assign aux_channel_n = 16'b0000_0000_0100_0000;

    assign aux_channel_p[6]  = vauxp6;
    assign aux_channel_n[6]  = vauxn6;
    assign den_in = enable;

    // Updated on every valid conversion result.
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            adc_value   <= 12'd0;
            gas_detected <= 1'b0;
        end else if (drdy_out) begin
            if (channel_out == 5'd6) begin
                adc_value <= do_out[15:4];
                if (do_out[15:4] >= THRESHOLD) begin
                    gas_detected <= 1'b1;
                end else if (do_out[15:4] < (THRESHOLD - 12'd180)) begin
                    gas_detected <= 1'b0;
                end
            end
        end
    end

    // Basys3 XADC wrapper patterned after Digilent's demo IP.
    XADC #(
        .INIT_40(16'h0000),
        .INIT_41(16'h210F),
        .INIT_42(16'h0400),
        .INIT_43(16'h0000),
        .INIT_44(16'h0000),
        .INIT_45(16'h0000),
        .INIT_46(16'h0000),
        .INIT_47(16'h0000),
        .INIT_48(16'h0000),
        .INIT_49(16'hC0C0),
        .INIT_4A(16'h0000),
        .INIT_4B(16'h0000),
        .INIT_4C(16'h0000),
        .INIT_4D(16'h0000),
        .INIT_4E(16'h0000),
        .INIT_4F(16'h0000),
        .INIT_50(16'hB5ED),
        .INIT_51(16'h57E4),
        .INIT_52(16'hA147),
        .INIT_53(16'hCA33),
        .INIT_54(16'hA93A),
        .INIT_55(16'h52C6),
        .INIT_56(16'h9555),
        .INIT_57(16'hAE4E),
        .INIT_58(16'h5999),
        .INIT_59(16'h0000),
        .INIT_5A(16'h0000),
        .INIT_5B(16'h0000),
        .INIT_5C(16'h5111),
        .SIM_DEVICE("7SERIES")
    ) xadc_i (
        .DADDR(daddr_in),
        .DCLK(clk),
        .DEN(den_in),
        .DI(di_in),
        .DWE(dwe_in),
        .RESET(1'b0),
        .CONVST(1'b0),
        .CONVSTCLK(1'b0),
        .VAUXP(aux_channel_p),
        .VAUXN(aux_channel_n),
        .BUSY(busy_out),
        .CHANNEL(channel_out),
        .DO(do_out),
        .DRDY(drdy_out),
        .EOC(enable),
        .EOS(eos_out),
        .JTAGBUSY(),
        .JTAGLOCKED(),
        .JTAGMODIFIED(),
        .MUXADDR(muxaddr_unused),
        .OT(alarm_unused),
        .VP(vp_in),
        .VN(vn_in)
    );

endmodule