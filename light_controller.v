`timescale 1ns/1ps
// Combined single-file version containing both the core and top modules.
// Use this file if you were getting "Module <light_controller_core> not found" -
// keeping both modules in one file avoids missing-source problems.
//
// - light_controller_core : preserved original logic (lamp_on = ldr_dark & ~ir_detect)
// - light_controller      : top wrapper (auto/manual selection) that instantiates the core
//
// Add this file to Vivado (Add Sources -> Add or Create Design Sources) and set
// the top module to `light_controller` in the project settings.

////////////////////////////////////////////////////////////////////////////////
// Combinational core (preserves your original lamp decision)
////////////////////////////////////////////////////////////////////////////////
module light_controller_core #(
    parameter IR_ACTIVE_LOW = 0
)(
    input  wire ldr_dark,
    input  wire ir_detect,
    output wire lamp_on
);

    // ORIGINAL logic preserved exactly: lamp_on = ldr_dark & ~ir_detect
    assign lamp_on = ldr_dark & ~ir_detect;

endmodule


////////////////////////////////////////////////////////////////////////////////
// Top-level wrapper (auto/manual) - instantiates the core (no recursion).
////////////////////////////////////////////////////////////////////////////////
module light_controller #(
    parameter LED_WIDTH = 5
)(
    input  wire ldr_dark,
    input  wire ir_detect,
    input  wire auto_mode,
    input  wire manual_on,
    output wire [LED_WIDTH-1:0] led
);

    // automatic decision from the core
    wire lamp_on_auto;
    light_controller_core #(
        .IR_ACTIVE_LOW(0)
    ) core_inst (
        .ldr_dark(ldr_dark),
        .ir_detect(ir_detect),
        .lamp_on(lamp_on_auto)
    );

    // select between auto logic and manual switch
    wire lamp_on_final;
    assign lamp_on_final = (auto_mode) ? lamp_on_auto : manual_on;

    // replicate the final lamp signal to all LEDs
    assign led = {LED_WIDTH{lamp_on_final}};

endmodule
