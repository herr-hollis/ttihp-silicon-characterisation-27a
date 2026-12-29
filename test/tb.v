`default_nettype none
`timescale 1ns / 1fs

// Test bench. In simulation every gate delay in src/cells.v is multiplied by the variable `slow`.
// The supply model below computes `slow` from the current that the running rings draw, so a crowd
// of rings makes the whole tile slower, as on a real chip.
//
// The supply numbers are ASSUMPTIONS for testing the logic and the measurement method. They are not
// simulated or measured values of the Tiny Tapeout chip.
module tb ();
    initial begin
        $dumpfile("tb.vcd");
`ifdef SHOW
        $dumpvars(1, act, clk, crowd_on, supply_mV, late, rescue, link, ring);
`else
        $dumpvars(1, clk, rst_n, ui_in, uio_in, uo_out, uio_out, crowd_on);
`endif
        #1;
    end

    reg clk;
    reg rst_n;
    reg ena;
    reg [7:0] ui_in;
    reg [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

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

    // names for the wave viewer (make SHOW=yes)
    reg  [79:0] act = "START";                                  // what is being shown, as text
    wire        crowd_on = user_project.core.u_bank.load & (user_project.core.level != 0);
    wire        late     = uio_out[6];                          // the last edge missed its deadline
    wire        rescue   = user_project.core.reflex;
    wire        link     = user_project.core.link;
    wire [7:0]  ring     = user_project.core.u_bank.c[7:0];     // crowd rings 0 to 7
    real        supply_mV = 1200.0;
    always @(dv) supply_mV = 1200.0 + 1000.0 * dv;

    // Short measurements, so that all tests run in a few minutes: 512 gate cycles instead of 65,536.
    // `make FULL=yes` simulates the real lengths.
`ifndef FULL_LENGTH
    defparam user_project.core.GATE_BITS = 9;
    defparam user_project.core.WARM_BITS = 6;
`endif

    // ---------------------------------------------------------------- supply model
    real slow = 1.0;             // delay factor of every gate
    real sens = 1.8;             // relative frequency change per volt (INV-11, simulated: 1.8 / V)
    real i_ring  = 0.17e-3;      // A, one crowd ring (estimate)
    real i_heavy = 0.43e-3;      // A, one heavy ring (estimate)
    real r_sw = 2.5;             // ohm, power switch and tile grid (assumed)
    real l_pk = 1.0e-9;          // H, package and board (assumed)
    real r_pk = 0.3;             // ohm, losses that damp the ringing (assumed)
    real c_die = 1.0e-9;         // F, capacitance of the whole chip (assumed)
    real dv_c = 0.0, i_l = 0.0;  // state: chip supply minus 1.2 V, inductor current
    real i_load = 0.0, dv = 0.0; // tile current, tile supply minus 1.2 V
    reg  supply_on = 0;          // 0: ideal supply
    real dt = 0.05e-9;
    integer n_crowd, n_heavy;

    wire       load  = user_project.core.u_bank.load;
    wire [3:0] level = user_project.core.u_bank.level;
    wire       heavy = user_project.core.u_bank.heavy;

    always begin
        if (!supply_on) @(posedge supply_on);
        #0.05;
        n_crowd = load ? ((level > 8) ? 64 : 8 * level) : 0;
        n_heavy = (load & heavy) ? 8 : 0;
        i_load  = n_crowd * i_ring + n_heavy * i_heavy;
        i_l     = i_l + dt * (0.0 - dv_c - r_pk * i_l) / l_pk;
        dv_c    = dv_c + dt * (i_l - i_load) / c_die;
        dv      = dv_c - r_sw * i_load;
        slow    = 1.0 / (1.0 + sens * dv);
    end

    // average relative speed during the counting windows: what an ideal instrument would report
    real    true_sum = 0.0;
    integer true_n = 0;
    always begin
        if (!(supply_on & user_project.core.win)) @(posedge (supply_on & user_project.core.win));
        #0.05;
        true_sum = true_sum + 1.0 / slow;
        true_n   = true_n + 1;
    end
endmodule
