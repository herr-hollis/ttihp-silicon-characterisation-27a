/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 *
 * Ring oscillators. Each ring has its own enable. While a ring is off, its output rests at 1, so
 * the read-out tree in si_core.v only sees the ring that is switched on.
 */

`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */

// Inverter ring: one NAND2 (enable) and N-1 inverters, N odd.
module ring_inv #(parameter N = 11) (input wire en, output wire out);
    wire [N-1:0] n;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            if (i == 0) begin : first
                (* keep *) ro_nand2 u (.A(en), .B(n[N-1]), .Y(n[0]));
            end else begin : rest
                (* keep *) ro_inv u (.A(n[i-1]), .Y(n[i]));
            end
        end
    endgenerate
    assign out = n[N-1];
endmodule

// Crowd ring: 11 stages, 2 of them small NAND2 (stage 0 for the enable, stage 3 for the link) and 9 inverters.
// A third small NAND2 (ux) passes the signal of this ring on to the next ring, but only while link = 1.
// link = 0: nb rests at 1. No signal of the neighbour reaches the ring, so it runs at its own speed.
// link = 1: nb follows the neighbour. The output of stage 3 falls when the later of the two signals arrives and
//           rises when the earlier one arrives, so the two edges are pulled together in every cycle.
// A ring that is off keeps nx at 1 and has no influence on the next ring. While its own neighbour runs with the link
// on, it does not oscillate, but its gates move along with the neighbour.
module ring_link
`ifdef COCOTB_SIM
    #(parameter integer ID = 0)    // simulation only: gives every ring its own speed
`endif
(
    input  wire en,
    input  wire link,
    input  wire nb,                // from the neighbour, rests at 1
    output wire nx,                // to the next ring, rests at 1
    output wire out
);
    wire [10:0] n;
    (* keep *) ro_nand2s u0 (.A(n[10]), .B(en), .Y(n[0]));
    (* keep *) ro_nand2s u3 (.A(n[2]), .B(nb), .Y(n[3]));
    (* keep *) ro_nand2s ux (.A(n[1]), .B(link), .Y(nx));
    genvar i;
    generate
        for (i = 1; i < 11; i = i + 1) begin : g_st
            if (i != 3) begin : inv
`ifdef COCOTB_SIM
                // simulation only: every ring gets its own speed, up to 0.8 % slower or faster
                (* keep *) ro_inv #(.PM(992 + (ID * 37) % 17)) u (.A(n[i-1]), .Y(n[i]));
`else
                (* keep *) ro_inv u (.A(n[i-1]), .Y(n[i]));
`endif
            end
        end
    endgenerate
    assign out = n[10];
endmodule

// Inverter ring with a fanout of 3: every stage also drives two extra inverters that are only a load.
module ring_fo3 (input wire en, output wire out);
    localparam N = 11;
    wire [N-1:0]   n;
    wire [2*N-1:0] load;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            if (i == 0) begin : first
                (* keep *) ro_nand2 u (.A(en), .B(n[N-1]), .Y(n[0]));
            end else begin : rest
                (* keep *) ro_inv u (.A(n[i-1]), .Y(n[i]));
            end
            (* keep *) ro_inv ul0 (.A(n[i]), .Y(load[2*i]));
            (* keep *) ro_inv ul1 (.A(n[i]), .Y(load[2*i+1]));
        end
    endgenerate
    assign out = n[N-1];
endmodule

// Drive-strength ring: NAND2 enable stage and 10 inverters that are all the same library cell
// (DRIVE 1, 4 or 8 = inv_1, inv_4 or inv_8). The NAND2 is the same in all three rings.
module ring_drive #(parameter DRIVE = 1) (input wire en, output wire out);
    localparam N = 11;
    wire [N-1:0] n;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            if (i == 0) begin : first
                (* keep *) ro_nand2 u (.A(en), .B(n[N-1]), .Y(n[0]));
            end else if (DRIVE == 1) begin : d1
                (* keep *) ro_inv_x1 u (.A(n[i-1]), .Y(n[i]));
            end else if (DRIVE == 4) begin : d4
                (* keep *) ro_inv_x4 u (.A(n[i-1]), .Y(n[i]));
            end else begin : d8
                (* keep *) ro_inv_x8 u (.A(n[i-1]), .Y(n[i]));
            end
        end
    endgenerate
    assign out = n[N-1];
endmodule

// Heavy load ring: five stages with big inverters. It is never measured; it only draws current.
module ring_heavy (input wire en);
    wire [4:0] n;
    (* keep *) ro_nand2  u0 (.A(en),   .B(n[4]), .Y(n[0]));
    (* keep *) ro_inv_x8 u1 (.A(n[0]), .Y(n[1]));
    (* keep *) ro_inv_x8 u2 (.A(n[1]), .Y(n[2]));
    (* keep *) ro_inv_x8 u3 (.A(n[2]), .Y(n[3]));
    (* keep *) ro_inv_x8 u4 (.A(n[3]), .Y(n[4]));
endmodule

// Library-cell rings. All have an odd number of inversions. Only stage 0 is gated, so exactly one
// edge runs around the ring. Unused gate inputs are held at a constant (hi or lo).
//  KIND  0: 11 x NAND2            1: 11 x NOR2              2: 11 x NAND3
//  KIND  3: 11 x AND-OR-INVERT    4: NAND2 + 10 x XOR2 (as inverters)
//  KIND  5: NAND2 + 5 x buffer    6: 11 x NAND4             7: 11 x NOR3
//  KIND  8: NAND2 + 5 x MUX2      9: NAND2 + 10 x XNOR2 (as inverters)
//  KIND 10: 11 x A22OI           11: NAND2 + 5 x AND2
module ring_cell #(parameter KIND = 0) (input wire en, output wire out);
    localparam N = (KIND == 5 || KIND == 8 || KIND == 11) ? 6 : 11;
    localparam IS_NOR = (KIND == 1 || KIND == 7);
    wire [N-1:0] n;
    wire hi, lo;
    ro_const u_c (.hi(hi), .lo(lo));
    wire gate0;                       // enable as stage 0 needs it: en, or its inverse for NOR gates
    genvar i;
    generate
        if (IS_NOR) begin : g_dis
            (* keep *) ro_inv u_dis (.A(en), .Y(gate0));
        end else begin : g_en
            assign gate0 = en;
        end
        for (i = 0; i < N; i = i + 1) begin : g_st
            wire prev;
            assign prev = (i == 0) ? n[N-1] : n[(i == 0) ? 0 : i-1];
            if (KIND == 0) begin : k
                (* keep *) ro_nand2 u (.A(prev), .B((i == 0) ? gate0 : hi), .Y(n[i]));
            end else if (KIND == 1) begin : k
                (* keep *) ro_nor2 u (.A(prev), .B((i == 0) ? gate0 : lo), .Y(n[i]));
            end else if (KIND == 2) begin : k
                (* keep *) ro_nand3 u (.A(prev), .B((i == 0) ? gate0 : hi), .C(hi), .Y(n[i]));
            end else if (KIND == 3) begin : k
                (* keep *) ro_aoi21 u (.A1(prev), .A2((i == 0) ? gate0 : hi), .B1(lo), .Y(n[i]));
            end else if (KIND == 6) begin : k
                (* keep *) ro_nand4 u (.A(prev), .B((i == 0) ? gate0 : hi), .C(hi), .D(hi), .Y(n[i]));
            end else if (KIND == 7) begin : k
                (* keep *) ro_nor3 u (.A(prev), .B((i == 0) ? gate0 : lo), .C(lo), .Y(n[i]));
            end else if (KIND == 10) begin : k
                (* keep *) ro_a22oi u (.A1(prev), .A2((i == 0) ? gate0 : hi), .B1(lo), .B2(lo), .Y(n[i]));
            end else if (i == 0) begin : k
                (* keep *) ro_nand2 u (.A(gate0), .B(prev), .Y(n[i]));
            end else if (KIND == 4) begin : k
                (* keep *) ro_xor2 u (.A(prev), .B(hi), .Y(n[i]));
            end else if (KIND == 5) begin : k
                (* keep *) ro_buf u (.A(prev), .Y(n[i]));
            end else if (KIND == 8) begin : k
                (* keep *) ro_mux2 u (.s(hi), .d0(lo), .d1(prev), .y(n[i]));
            end else if (KIND == 9) begin : k
                (* keep *) ro_xnor2 u (.A(prev), .B(lo), .Y(n[i]));
            end else begin : k
                (* keep *) ro_and2 u (.A(prev), .B(hi), .Y(n[i]));
            end
        end
    endgenerate
    // a stopped NOR ring rests at 0 on even stages, so its output is taken one stage earlier
    assign out = IS_NOR ? n[N-2] : n[N-1];
endmodule

// Delay line with 0 to 63 steps of the library delay cell, built from blocks of 1, 2, 4, 8, 16 and
// 32 steps. Each bit of tap puts one block into the path or skips it.
module delay_line (input wire in, input wire [5:0] tap, output wire out);
    wire [6:0] n;
    assign n[0] = in;
    genvar b, i;
    generate
        for (b = 0; b < 6; b = b + 1) begin : g_blk
            wire [(1<<b):0] d;
            assign d[0] = n[b];
            for (i = 0; i < (1<<b); i = i + 1) begin : g_dly
                (* keep *) ro_dly u (.A(d[i]), .X(d[i+1]));
            end
            (* keep *) ro_mux2 u_m (.s(tap[b]), .d0(n[b]), .d1(d[1<<b]), .y(n[b+1]));
        end
    endgenerate
    assign out = n[6];
endmodule
`default_nettype wire
