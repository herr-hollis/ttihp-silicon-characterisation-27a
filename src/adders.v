/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 *
 * Six real adders, each closed into a loop through its carry path, so the loop frequency shows how
 * fast the carry travels. The adders are complete (sum and carry out) and are checked in simulation
 * (test/adder/tb_adders.v).
 */

`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */

// ---------------------------------------------------------------- adders
// All adders are real adders (sum and carry out), built from kept gate wrappers.
// They are tested exhaustively in simulation; in the oscillator loops only the
// carry path is used.

// Ripple-carry adder of N bits
module adder_ripple #(parameter N = 8) (
    input  wire [N-1:0] a,
    input  wire [N-1:0] b,
    input  wire         cin,
    output wire [N-1:0] sum,
    output wire         cout
);
    wire [N:0] c;
    assign c[0] = cin;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_fa
            (* keep *) ro_fa u (.a(a[i]), .b(b[i]), .cin(c[i]), .sum(sum[i]), .cout(c[i+1]));
        end
    endgenerate
    assign cout = c[N];
endmodule

// 8-bit carry-skip adder: two 4-bit ripple blocks, each with a skip mux
module adder_skip8 (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire       cin,
    output wire [7:0] sum,
    output wire       cout
);
    wire [7:0] p;
    wire [4:0] cr0;      // ripple carries, block 0
    wire [4:0] cr1;      // ripple carries, block 1
    wire       cb0, pb0, pb1, t00, t01, t10, t11;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_p
            (* keep *) ro_xor2 u (.A(a[i]), .B(b[i]), .Y(p[i]));
        end
        for (i = 0; i < 4; i = i + 1) begin : g_b0
            (* keep *) ro_fa u (.a(a[i]), .b(b[i]), .cin(cr0[i]), .sum(sum[i]), .cout(cr0[i+1]));
        end
        for (i = 0; i < 4; i = i + 1) begin : g_b1
            (* keep *) ro_fa u (.a(a[i+4]), .b(b[i+4]), .cin(cr1[i]), .sum(sum[i+4]), .cout(cr1[i+1]));
        end
    endgenerate
    assign cr0[0] = cin;
    assign cr1[0] = cb0;
    (* keep *) ro_and2 u_t00 (.A(p[0]), .B(p[1]), .Y(t00));
    (* keep *) ro_and2 u_t01 (.A(p[2]), .B(p[3]), .Y(t01));
    (* keep *) ro_and2 u_pb0 (.A(t00),  .B(t01),  .Y(pb0));
    (* keep *) ro_and2 u_t10 (.A(p[4]), .B(p[5]), .Y(t10));
    (* keep *) ro_and2 u_t11 (.A(p[6]), .B(p[7]), .Y(t11));
    (* keep *) ro_and2 u_pb1 (.A(t10),  .B(t11),  .Y(pb1));
    // block carry out: skip the block (pass its carry in) when every bit propagates
    (* keep *) ro_mux2 u_m0 (.s(pb0), .d0(cr0[4]), .d1(cin), .y(cb0));
    (* keep *) ro_mux2 u_m1 (.s(pb1), .d0(cr1[4]), .d1(cb0), .y(cout));
endmodule

// Kogge-Stone adder with N = 2^LV bits (carry in merged into bit 0 generate)
module adder_ks #(parameter N = 8, parameter LV = 3) (
    input  wire [N-1:0] a,
    input  wire [N-1:0] b,
    input  wire         cin,
    output wire [N-1:0] sum,
    output wire         cout
);
    wire [N-1:0] p, gen0;
    wire         g0m;
    genvar i, l;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_pg
            (* keep *) ro_xor2 up (.A(a[i]), .B(b[i]), .Y(p[i]));
            (* keep *) ro_and2 ug (.A(a[i]), .B(b[i]), .Y(gen0[i]));
        end
    endgenerate
    (* keep *) ro_ao21 u_cin (.A1(p[0]), .A2(cin), .B1(gen0[0]), .Y(g0m));
    // Level l joins each bit with the bit 2^l places below. gg and pp hold all levels, N bits each.
    wire [N*(LV+1)-1:0] gg, pp;
    assign gg[N-1:0] = {gen0[N-1:1], g0m};
    assign pp[N-1:0] = p;
    generate
        for (l = 0; l < LV; l = l + 1) begin : g_lv
            for (i = 0; i < N; i = i + 1) begin : g_bit
                if (i < (1 << l)) begin : pass
                    assign gg[N*(l+1)+i] = gg[N*l+i];
                    assign pp[N*(l+1)+i] = pp[N*l+i];
                end else begin : cmb
                    (* keep *) ro_ao21 ug (.A1(pp[N*l+i]), .A2(gg[N*l+i-(1<<l)]), .B1(gg[N*l+i]), .Y(gg[N*(l+1)+i]));
                    if (i >= (2 << l)) begin : hasp
                        (* keep *) ro_and2 up (.A(pp[N*l+i]), .B(pp[N*l+i-(1<<l)]), .Y(pp[N*(l+1)+i]));
                    end else begin : nop
                        assign pp[N*(l+1)+i] = pp[N*l+i];
                    end
                end
            end
        end
        for (i = 0; i < N; i = i + 1) begin : g_s
            if (i == 0) begin : s0
                (* keep *) ro_xor2 us (.A(p[0]), .B(cin), .Y(sum[0]));
            end else begin : sn
                (* keep *) ro_xor2 us (.A(p[i]), .B(gg[N*LV+i-1]), .Y(sum[i]));
            end
        end
    endgenerate
    assign cout = gg[N*LV+N-1];
endmodule

// 8-bit Brent-Kung adder (carry in merged into bit 0 generate)
module adder_bk8 (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire       cin,
    output wire [7:0] sum,
    output wire       cout
);
    wire [7:0] p, g0;
    wire       g0m;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_pg
            (* keep *) ro_xor2 up (.A(a[i]), .B(b[i]), .Y(p[i]));
            (* keep *) ro_and2 ug (.A(a[i]), .B(b[i]), .Y(g0[i]));
        end
    endgenerate
    (* keep *) ro_ao21 u_cin (.A1(p[0]), .A2(cin), .B1(g0[0]), .Y(g0m));
    wire G00 = g0m;
    // up-sweep
    wire G11, G13, P13, G15, P15, G17, P17, G23, G27, P27, G37;
    (* keep *) ro_ao21 u11 (.A1(p[1]), .A2(G00), .B1(g0[1]), .Y(G11));
    (* keep *) ro_ao21 u13 (.A1(p[3]), .A2(g0[2]), .B1(g0[3]), .Y(G13));
    (* keep *) ro_and2 u13p (.A(p[3]), .B(p[2]), .Y(P13));
    (* keep *) ro_ao21 u15 (.A1(p[5]), .A2(g0[4]), .B1(g0[5]), .Y(G15));
    (* keep *) ro_and2 u15p (.A(p[5]), .B(p[4]), .Y(P15));
    (* keep *) ro_ao21 u17 (.A1(p[7]), .A2(g0[6]), .B1(g0[7]), .Y(G17));
    (* keep *) ro_and2 u17p (.A(p[7]), .B(p[6]), .Y(P17));
    (* keep *) ro_ao21 u23 (.A1(P13), .A2(G11), .B1(G13), .Y(G23));
    (* keep *) ro_ao21 u27 (.A1(P17), .A2(G15), .B1(G17), .Y(G27));
    (* keep *) ro_and2 u27p (.A(P17), .B(P15), .Y(P27));
    (* keep *) ro_ao21 u37 (.A1(P27), .A2(G23), .B1(G27), .Y(G37));
    // down-sweep
    wire G02, G04, G05, G06;
    (* keep *) ro_ao21 u02 (.A1(p[2]), .A2(G11), .B1(g0[2]), .Y(G02));
    (* keep *) ro_ao21 u04 (.A1(p[4]), .A2(G23), .B1(g0[4]), .Y(G04));
    (* keep *) ro_ao21 u05 (.A1(P15), .A2(G23), .B1(G15), .Y(G05));
    (* keep *) ro_ao21 u06 (.A1(p[6]), .A2(G05), .B1(g0[6]), .Y(G06));
    wire [7:0] gf = {G37, G06, G05, G04, G23, G02, G11, G00};   // carry out of each bit
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_s
            if (i == 0) begin : s0
                (* keep *) ro_xor2 us (.A(p[0]), .B(cin), .Y(sum[0]));
            end else begin : sn
                (* keep *) ro_xor2 us (.A(p[i]), .B(gf[i-1]), .Y(sum[i]));
            end
        end
    endgenerate
    assign cout = G37;
endmodule

// ---------------------------------------------------------------- adder loops
// The loop input is the lowest operand bit a0 (b = 0, cin = 1, other a bits = 1), so
// a0 propagates through the whole carry structure to the carry out. A NAND with the
// enable feeds the carry out back to a0: one inversion, so the loop oscillates.
// KIND 0: 16-bit ripple  1: 8-bit carry-skip  2: 8-bit Brent-Kung  3: 8-bit Kogge-Stone  4: 16-bit Kogge-Stone
module adder_loop #(parameter KIND = 0) (input wire en, output wire out);
    wire a0;
    wire cout;
    wire hi, lo;
    ro_const u_c (.hi(hi), .lo(lo));
    generate
        if (KIND == 0) begin : k0
            wire [15:0] a = {{15{hi}}, a0};
            wire [15:0] s;
            adder_ripple #(.N(16)) u (.a(a), .b({16{lo}}), .cin(hi), .sum(s), .cout(cout));
        end else if (KIND == 1) begin : k1
            wire [7:0] a = {{7{hi}}, a0};
            wire [7:0] s;
            adder_skip8 u (.a(a), .b({8{lo}}), .cin(hi), .sum(s), .cout(cout));
        end else if (KIND == 2) begin : k2
            wire [7:0] a = {{7{hi}}, a0};
            wire [7:0] s;
            adder_bk8 u (.a(a), .b({8{lo}}), .cin(hi), .sum(s), .cout(cout));
        end else if (KIND == 3) begin : k3
            wire [7:0] a = {{7{hi}}, a0};
            wire [7:0] s;
            adder_ks #(.N(8), .LV(3)) u (.a(a), .b({8{lo}}), .cin(hi), .sum(s), .cout(cout));
        end else begin : k4
            wire [15:0] a = {{15{hi}}, a0};
            wire [15:0] s;
            adder_ks #(.N(16), .LV(4)) u (.a(a), .b({16{lo}}), .cin(hi), .sum(s), .cout(cout));
        end
    endgenerate
    ro_nand2 u_fb (.A(en), .B(cout), .Y(a0));
    assign out = cout;
endmodule

// 8-bit ripple-carry adder in a loop: a = 11111111, b = 0 so a carry at cin
// runs through every bit; NAND(en, cout) feeds it back to cin, one inversion in the loop.
module adder_loop_ripple (input wire en, output wire out);
    wire one, zero;
    ro_const u_c (.hi(one), .lo(zero));
    wire [8:0] c;
    wire [7:0] s;
    ro_nand2 u_fb (.A(en), .B(c[8]), .Y(c[0]));
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_fa
            (* keep *) ro_fa u (.a(one), .b(zero), .cin(c[i]), .sum(s[i]), .cout(c[i+1]));
        end
    endgenerate
    assign out = c[8];
endmodule

// 8-bit carry-select adder in a loop: low 4 bits ripple, high 4 bits computed
// for carry-in 0 and 1, and a mux picks one using the carry out of the low half.
module adder_loop_select (input wire en, output wire out);
    wire one, zero;
    ro_const u_c (.hi(one), .lo(zero));
    wire [4:0] cl;
    wire [4:0] c0;
    wire [4:0] c1;
    wire [3:0] sl, s0, s1;
    wire cout;
    ro_nand2 u_fb (.A(en), .B(cout), .Y(cl[0]));
    assign c0[0] = zero;
    assign c1[0] = one;
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_lo
            (* keep *) ro_fa u (.a(one), .b(zero), .cin(cl[i]), .sum(sl[i]), .cout(cl[i+1]));
        end
        for (i = 0; i < 4; i = i + 1) begin : g_h0
            (* keep *) ro_fa u (.a(one), .b(zero), .cin(c0[i]), .sum(s0[i]), .cout(c0[i+1]));
        end
        for (i = 0; i < 4; i = i + 1) begin : g_h1
            (* keep *) ro_fa u (.a(one), .b(zero), .cin(c1[i]), .sum(s1[i]), .cout(c1[i+1]));
        end
    endgenerate
    (* keep *) ro_mux2 u_mux (.s(cl[4]), .d0(c0[4]), .d1(c1[4]), .y(cout));
    assign out = cout;
endmodule
`default_nettype wire
