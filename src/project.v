/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Silicon art: the geometry comes from macros/si_art.gds (TopMetal1), not from logic.
(* blackbox *) (* keep *)
module si_art ();
endmodule

module tt_um_herrhollis_si_characterisation (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);
    wire       div_out;
    wire       gate_done;
    wire       trng_bit;
    wire [7:0] data;

    si_core core (
        .clk       (clk),
        .rst_n     (rst_n),
        .gate_start(ui_in[0]),
        .ring_en   (ui_in[1]),
        .div_sel   (ui_in[3:2]),
        .byte_sel  (ui_in[4]),
        .osc_sel   ({uio_in[7], uio_in[3:2], ui_in[7:5]}),
        .heat_en   (uio_in[4]),
        .stress_en (uio_in[5]),
        .data      (data),
        .gate_done (gate_done),
        .div_out   (div_out),
        .trng_bit  (trng_bit)
    );

    (* keep *)
    si_art art();

    assign uo_out  = data;
    assign uio_out = {1'b0, trng_bit, 4'b0000, div_out, gate_done};
    assign uio_oe  = 8'b01000011;

    // unused inputs
    wire _unused = &{ena, uio_in[6], uio_in[1:0], 1'b0};
endmodule
