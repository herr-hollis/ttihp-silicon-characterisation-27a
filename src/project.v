/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Silicon art: the geometry comes from macros/si_art.gds (Metal4), not from logic.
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
    wire       done, osc_mon, miss, audio;
    wire [7:0] data;

    si_core core (
        .clk    (clk),
        .rst_n  (rst_n),
        .din    (ui_in),
        .addr   (uio_in[4:2]),
        .wr     (uio_in[5]),
        .data   (data),
        .done   (done),
        .osc_mon(osc_mon),
        .audio  (audio),
        .miss   (miss)
    );

    (* keep *)
    si_art art();

    assign uo_out  = data;
    assign uio_out = {audio, miss, 4'b0000, osc_mon, done};
    assign uio_oe  = 8'b11000011;

    // unused inputs
    wire _unused = &{ena, uio_in[7:6], uio_in[1:0], 1'b0};
endmodule
