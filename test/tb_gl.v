`default_nettype none
`timescale 1ns / 1ps

// Test bench for the gate-level test: the netlist of the finished layout, without wire delays.
module tb ();
    reg clk;
    reg rst_n;
    reg ena;
    reg [7:0] ui_in;
    reg [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;
    wire done    = uio_out[0];
    wire osc_div = uio_out[1];     // selected ring divided by 256
    wire late    = uio_out[6];     // path test: the last edge came too late

    tt_um_herrhollis_si_characterisation user_project (
        .ui_in  (ui_in),
        .uo_out (uo_out),
        .uio_in (uio_in),
        .uio_out(uio_out),
        .uio_oe (uio_oe),
        .ena    (ena),
        .clk    (clk),
        .rst_n  (rst_n)
    );
endmodule
