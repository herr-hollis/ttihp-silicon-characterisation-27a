`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNUSEDPARAM */
`ifdef COCOTB_SIM
`timescale 1ns/1fs
`endif
// Silicon Characterisation Project, version 2 (pre-silicon).
// A bank of 34 selectable oscillators and adder loops shares one divider and one gated
// counter. Every gate is a tiny wrapper module with its own hierarchy, so synthesis
// cannot merge, resize or constant-fold the loops. The #delays are simulation-only
// (compiled under COCOTB_SIM) and are NOT silicon numbers.

// ---------------------------------------------------------------- gate wrappers
(* keep_hierarchy *)
module ro_inv (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign #0.0265 Y = ~A;
`else
    assign Y = ~A;
`endif
endmodule

(* keep_hierarchy *)
module ro_buf (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign #0.045 Y = A;
`else
    assign Y = A;
`endif
endmodule

(* keep_hierarchy *)
module ro_nand2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign #0.0265 Y = ~(A & B);
`else
    assign Y = ~(A & B);
`endif
endmodule

(* keep_hierarchy *)
module ro_nand3 (input wire A, input wire B, input wire C, output wire Y);
`ifdef COCOTB_SIM
    assign #0.032 Y = ~(A & B & C);
`else
    assign Y = ~(A & B & C);
`endif
endmodule

(* keep_hierarchy *)
module ro_nor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign #0.0265 Y = ~(A | B);
`else
    assign Y = ~(A | B);
`endif
endmodule

// AND-OR-INVERT: Y = ~((A1 & A2) | B1)
(* keep_hierarchy *)
module ro_aoi21 (input wire A1, input wire A2, input wire B1, output wire Y);
`ifdef COCOTB_SIM
    assign #0.03 Y = ~((A1 & A2) | B1);
`else
    assign Y = ~((A1 & A2) | B1);
`endif
endmodule

(* keep_hierarchy *)
module ro_xor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign #0.05 Y = A ^ B;
`else
    assign Y = A ^ B;
`endif
endmodule

(* keep_hierarchy *)
module ro_and2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign #0.04 Y = A & B;
`else
    assign Y = A & B;
`endif
endmodule

// AND-OR: Y = (A1 & A2) | B1  (the prefix operator of lookahead adders)
(* keep_hierarchy *)
module ro_ao21 (input wire A1, input wire A2, input wire B1, output wire Y);
`ifdef COCOTB_SIM
    assign #0.05 Y = (A1 & A2) | B1;
`else
    assign Y = (A1 & A2) | B1;
`endif
endmodule

// Full adder, kept as one block so constant inputs outside it are not folded in
(* keep_hierarchy *)
module ro_fa (input wire a, input wire b, input wire cin, output wire sum, output wire cout);
`ifdef COCOTB_SIM
    assign #0.06 sum  = a ^ b ^ cin;
    assign #0.06 cout = (a & b) | (cin & (a ^ b));
`else
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (cin & (a ^ b));
`endif
endmodule

(* keep_hierarchy *)
module ro_mux2 (input wire s, input wire d0, input wire d1, output wire y);
`ifdef COCOTB_SIM
    assign #0.04 y = s ? d1 : d0;
`else
    assign y = s ? d1 : d0;
`endif
endmodule

// ---------------------------------------------------------------- inverter rings
// N-stage ring (N odd). KIND 0: NAND2 enable + (N-1) inverters.
// KIND 1: N NAND2 stages (stage 0 gated by en, others tied high). KIND 2: N NOR2 stages
// (stage 0 gated by dis, others tied low). Only stage 0 is gated so one edge circulates.
module ring_n #(parameter N = 11, parameter KIND = 0) (
    input  wire en,
    input  wire dis,
    output wire out
);
    wire [N-1:0] n;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            wire prev = (i == 0) ? n[N-1] : n[i-1];
            if (KIND == 0) begin : k0
                if (i == 0) begin : first
                    (* keep *) ro_nand2 u (.A(en), .B(prev), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_inv u (.A(prev), .Y(n[i]));
                end
            end else if (KIND == 1) begin : k1
                if (i == 0) begin : first
                    (* keep *) ro_nand2 u (.A(prev), .B(en), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_nand2 u (.A(prev), .B(1'b1), .Y(n[i]));
                end
            end else begin : k2
                if (i == 0) begin : first
                    (* keep *) ro_nor2 u (.A(prev), .B(dis), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_nor2 u (.A(prev), .B(1'b0), .Y(n[i]));
                end
            end
        end
    endgenerate
    assign out = n[N-1];
endmodule

// Library-cell rings. All have an odd number of inversions, stage 0 gated by en.
// KIND 0: 11 x NAND3 (extra inputs tied high)   KIND 1: 11 x AND-OR-INVERT (as NAND2)
// KIND 2: NAND2 + 10 x XOR2 used as inverters   KIND 3: NAND2 + 5 non-inverting buffers
module ring_cell #(parameter KIND = 0) (
    input  wire en,
    output wire out
);
    localparam N = (KIND == 3) ? 6 : 11;
    wire [N-1:0] n;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            wire prev = (i == 0) ? n[N-1] : n[i-1];
            if (KIND == 0) begin : k0
                if (i == 0) begin : first
                    (* keep *) ro_nand3 u (.A(prev), .B(en), .C(1'b1), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_nand3 u (.A(prev), .B(1'b1), .C(1'b1), .Y(n[i]));
                end
            end else if (KIND == 1) begin : k1
                if (i == 0) begin : first
                    (* keep *) ro_aoi21 u (.A1(prev), .A2(en), .B1(1'b0), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_aoi21 u (.A1(prev), .A2(1'b1), .B1(1'b0), .Y(n[i]));
                end
            end else if (KIND == 2) begin : k2
                if (i == 0) begin : first
                    (* keep *) ro_nand2 u (.A(en), .B(prev), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_xor2 u (.A(prev), .B(1'b1), .Y(n[i]));
                end
            end else begin : k3
                if (i == 0) begin : first
                    (* keep *) ro_nand2 u (.A(en), .B(prev), .Y(n[i]));
                end else begin : rest
                    (* keep *) ro_buf u (.A(prev), .Y(n[i]));
                end
            end
        end
    endgenerate
    assign out = n[N-1];
endmodule

// 11-stage ring in which every stage also drives two extra inverter inputs
// (fanout of 3). The extra inverters have no other use: they are only a load.
module ring_fo3 (
    input  wire en,
    output wire out
);
    localparam N = 11;
    wire [N-1:0] n;
    wire [2*N-1:0] load;
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_st
            wire prev = (i == 0) ? n[N-1] : n[i-1];
            if (i == 0) begin : first
                (* keep *) ro_nand2 u (.A(en), .B(prev), .Y(n[i]));
            end else begin : rest
                (* keep *) ro_inv u (.A(prev), .Y(n[i]));
            end
            (* keep *) ro_inv ul0 (.A(n[i]), .Y(load[2*i]));
            (* keep *) ro_inv ul1 (.A(n[i]), .Y(load[2*i+1]));
        end
    endgenerate
    assign out = n[N-1];
endmodule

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

// 8-bit Kogge-Stone adder (carry in merged into bit 0 generate)
module adder_ks8 (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire       cin,
    output wire [7:0] sum,
    output wire       cout
);
    wire [7:0] p, gen0;
    wire       g0m;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_pg
            (* keep *) ro_xor2 up (.A(a[i]), .B(b[i]), .Y(p[i]));
            (* keep *) ro_and2 ug (.A(a[i]), .B(b[i]), .Y(gen0[i]));
        end
    endgenerate
    (* keep *) ro_ao21 u_cin (.A1(p[0]), .A2(cin), .B1(gen0[0]), .Y(g0m));
    wire [7:0] G0 = {gen0[7:1], g0m};
    wire [7:0] G1, P1, G2, P2, G3;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_l1
            if (i < 1) begin : pass
                assign G1[i] = G0[i];
                assign P1[i] = p[i];
            end else begin : cmb
                (* keep *) ro_ao21 ug (.A1(p[i]), .A2(G0[i-1]), .B1(G0[i]), .Y(G1[i]));
                if (i >= 2) begin : hasp
                    (* keep *) ro_and2 up (.A(p[i]), .B(p[i-1]), .Y(P1[i]));
                end else begin : nop
                    assign P1[i] = p[i];
                end
            end
        end
        for (i = 0; i < 8; i = i + 1) begin : g_l2
            if (i < 2) begin : pass
                assign G2[i] = G1[i];
                assign P2[i] = P1[i];
            end else begin : cmb
                (* keep *) ro_ao21 ug (.A1(P1[i]), .A2(G1[i-2]), .B1(G1[i]), .Y(G2[i]));
                if (i >= 4) begin : hasp
                    (* keep *) ro_and2 up (.A(P1[i]), .B(P1[i-2]), .Y(P2[i]));
                end else begin : nop
                    assign P2[i] = P1[i];
                end
            end
        end
        for (i = 0; i < 8; i = i + 1) begin : g_l3
            if (i < 4) begin : pass
                assign G3[i] = G2[i];
            end else begin : cmb
                (* keep *) ro_ao21 ug (.A1(P2[i]), .A2(G2[i-4]), .B1(G2[i]), .Y(G3[i]));
            end
        end
        for (i = 0; i < 8; i = i + 1) begin : g_s
            if (i == 0) begin : s0
                (* keep *) ro_xor2 us (.A(p[0]), .B(cin), .Y(sum[0]));
            end else begin : sn
                (* keep *) ro_xor2 us (.A(p[i]), .B(G3[i-1]), .Y(sum[i]));
            end
        end
    endgenerate
    assign cout = G3[7];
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
// KIND 0: 16-bit ripple  1: 8-bit carry-skip  2: 8-bit Brent-Kung  3: 8-bit Kogge-Stone
module adder_loop #(parameter KIND = 0) (input wire en, output wire out);
    wire a0;
    wire cout;
    generate
        if (KIND == 0) begin : k0
            wire [15:0] a = {15'h7fff, a0};
            wire [15:0] s;
            adder_ripple #(.N(16)) u (.a(a), .b(16'h0000), .cin(1'b1), .sum(s), .cout(cout));
        end else if (KIND == 1) begin : k1
            wire [7:0] a = {7'h7f, a0};
            wire [7:0] s;
            adder_skip8 u (.a(a), .b(8'h00), .cin(1'b1), .sum(s), .cout(cout));
        end else if (KIND == 2) begin : k2
            wire [7:0] a = {7'h7f, a0};
            wire [7:0] s;
            adder_bk8 u (.a(a), .b(8'h00), .cin(1'b1), .sum(s), .cout(cout));
        end else begin : k3
            wire [7:0] a = {7'h7f, a0};
            wire [7:0] s;
            adder_ks8 u (.a(a), .b(8'h00), .cin(1'b1), .sum(s), .cout(cout));
        end
    endgenerate
    ro_nand2 u_fb (.A(en), .B(cout), .Y(a0));
    assign out = cout;
endmodule

// 8-bit ripple-carry adder in a loop (version 1): a = 11111111, b = 0 so a carry at cin
// runs through every bit; NAND(en, cout) feeds it back to cin, one inversion in the loop.
module adder_loop_ripple (input wire en, output wire out);
    wire one = 1'b1;
    wire zero = 1'b0;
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

// 8-bit carry-select adder in a loop (version 1): low 4 bits ripple, high 4 bits computed
// for carry-in 0 and 1, and a mux picks one using the carry out of the low half.
module adder_loop_select (input wire en, output wire out);
    wire one = 1'b1;
    wire zero = 1'b0;
    wire [4:0] cl;
    wire [4:0] c0;
    wire [4:0] c1;
    wire [3:0] sl, s0, s1;
    wire cout;
    ro_nand2 u_fb (.A(en), .B(cout), .Y(cl[0]));
    assign c0[0] = 1'b0;
    assign c1[0] = 1'b1;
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

// ---------------------------------------------------------------- heater
// N free-running 11-stage rings that only exist to dissipate power. They run when en = 1.
module heater #(parameter N = 20) (input wire en);
    wire [N-1:0] h;
    genvar k;
    generate
        for (k = 0; k < N; k = k + 1) begin : g_h
            ring_n #(.N(11), .KIND(0)) u (.en(en), .dis(1'b0), .out(h[k]));
        end
    endgenerate
endmodule

// ---------------------------------------------------------------- oscillator bank
// osc_sel picks one output (0 when the slot is unused).
//  0: ring 11 inv       1-16: 16 identical rings (mismatch array)
// 17: ring 5            18: ring 21       19: ring 11 NAND2   20: ring 11 NOR2
// 21: ripple 8 loop     22: carry-select 8 loop
// 23: ripple 16 loop    24: carry-skip 8  25: Brent-Kung 8    26: Kogge-Stone 8
// 27: aging ring A (stress ring)          28: aging ring B (reference)
// 29: NAND3 ring        30: AOI ring      31: XOR ring        32: buffer-chain ring
// 33: fanout-3 loaded ring                34-63: off (0)
module osc_bank (
    input  wire        en,
    input  wire        stress_en,
    input  wire [5:0]  osc_sel,
    output wire [4:0]  raw,
    output wire        sel_out
);
    wire dis = ~en;
    wire [63:0] o;
    ring_n #(.N(11), .KIND(0)) u_r0 (.en(en), .dis(dis), .out(o[0]));
    genvar m;
    generate
        for (m = 1; m <= 16; m = m + 1) begin : g_mm
            ring_n #(.N(11), .KIND(0)) u (.en(en), .dis(dis), .out(o[m]));
        end
    endgenerate
    ring_n #(.N(5),  .KIND(0)) u_r5  (.en(en), .dis(dis), .out(o[17]));
    ring_n #(.N(21), .KIND(0)) u_r21 (.en(en), .dis(dis), .out(o[18]));
    ring_n #(.N(11), .KIND(1)) u_rn  (.en(en), .dis(dis), .out(o[19]));
    ring_n #(.N(11), .KIND(2)) u_rr  (.en(en), .dis(dis), .out(o[20]));
    adder_loop_ripple u_arc (.en(en), .out(o[21]));
    adder_loop_select u_acs (.en(en), .out(o[22]));
    adder_loop #(.KIND(0)) u_ar16 (.en(en), .out(o[23]));
    adder_loop #(.KIND(1)) u_ask  (.en(en), .out(o[24]));
    adder_loop #(.KIND(2)) u_abk  (.en(en), .out(o[25]));
    adder_loop #(.KIND(3)) u_aks  (.en(en), .out(o[26]));
    // aging pair: ring A also runs on stress_en alone (stress), ring B only when measured
    ring_n #(.N(11), .KIND(0)) u_ageA (.en(en | stress_en), .dis(1'b0), .out(o[27]));
    ring_n #(.N(11), .KIND(0)) u_ageB (.en(en),             .dis(1'b0), .out(o[28]));
    ring_cell #(.KIND(0)) u_rc3 (.en(en), .out(o[29]));
    ring_cell #(.KIND(1)) u_rao (.en(en), .out(o[30]));
    ring_cell #(.KIND(2)) u_rxo (.en(en), .out(o[31]));
    ring_cell #(.KIND(3)) u_rbf (.en(en), .out(o[32]));
    ring_fo3  u_rfo (.en(en), .out(o[33]));
    assign o[63:34] = 30'b0;
    assign raw = o[4:0];
    assign sel_out = o[osc_sel];
endmodule

// ---------------------------------------------------------------- divider and counter
// One toggle flip-flop: divides its clock by 2
module ro_tff (input wire clk_in, input wire rst_n, output reg q);
    always @(posedge clk_in or negedge rst_n)
        if (!rst_n) q <= 1'b0; else q <= ~q;
endmodule

module ro_divider (input wire in, input wire rst_n, output wire [11:0] q);
    ro_tff u_t0 (.clk_in(in), .rst_n(rst_n), .q(q[0]));
    genvar i;
    generate
        for (i = 1; i < 12; i = i + 1) begin : g_div
            ro_tff u_t (.clk_in(q[i-1]), .rst_n(rst_n), .q(q[i]));
        end
    endgenerate
endmodule

module si_core #(parameter GATE_CYCLES = 65536, parameter N_HEAT = 20) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       ring_en,
    input  wire       heat_en,      // 1 = heater rings run (local self-heating)
    input  wire       stress_en,    // 1 = aging ring A runs even when ring_en = 0
    input  wire       gate_start,   // rising edge starts a measurement
    input  wire [1:0] div_sel,      // 0:/64 1:/256 2:/1024 3:/4096
    input  wire       byte_sel,     // 0: count[7:0]  1: count[15:8]
    input  wire [5:0] osc_sel,      // which oscillator is measured
    output wire [7:0] data,
    output wire       gate_done,
    output wire       div_out,
    output wire       trng_bit      // XOR of rings 0-4 sampled on each div_out rising edge
);
    wire osc_out;
    wire [4:0] raw;
    osc_bank u_bank (.en(ring_en), .stress_en(stress_en), .osc_sel(osc_sel), .raw(raw),
                     .sel_out(osc_out));

    heater #(.N(N_HEAT)) u_heat (.en(heat_en));

    wire [11:0] q;
    ro_divider u_div (.in(osc_out), .rst_n(rst_n), .q(q));

    reg tap;
    always @(*) begin
        case (div_sel)
            2'd0: tap = q[5];
            2'd1: tap = q[7];
            2'd2: tap = q[9];
            default: tap = q[11];
        endcase
    end
    assign div_out = tap;

    // entropy source: five free-running rings XORed, sampled by the divided clock
    reg trng;
    always @(posedge tap or negedge rst_n)
        if (!rst_n) trng <= 1'b0; else trng <= ^raw;
    assign trng_bit = trng;

    // ---- gate controller (clk domain) ----
    localparam S_IDLE = 3'd0, S_CLR = 3'd1, S_GATE = 3'd2, S_SETTLE = 3'd3, S_DONE = 3'd4;
    reg [2:0]  state;
    reg [16:0] tcnt;
    reg        start_d;
    reg        gate, clr, done;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; tcnt <= 0; start_d <= 0;
            gate <= 0; clr <= 0; done <= 0;
        end else begin
            start_d <= gate_start;
            case (state)
                S_IDLE, S_DONE: begin
                    if (gate_start & ~start_d) begin
                        state <= S_CLR; tcnt <= 0; clr <= 1; done <= 0;
                    end
                end
                S_CLR: begin
                    tcnt <= tcnt + 1;
                    if (tcnt == 17'd7) begin
                        clr <= 0; gate <= 1; tcnt <= 0; state <= S_GATE;
                    end
                end
                S_GATE: begin
                    tcnt <= tcnt + 1;
                    if (tcnt == GATE_CYCLES - 1) begin
                        gate <= 0; tcnt <= 0; state <= S_SETTLE;
                    end
                end
                S_SETTLE: begin
                    tcnt <= tcnt + 1;
                    if (tcnt == 17'd1023) begin
                        done <= 1; state <= S_DONE;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

    // ---- counter (divided-clock domain) ----
    reg g1, g2;
    reg [15:0] cnt;
    wire cnt_rst_n = rst_n & ~clr;
    always @(posedge tap or negedge rst_n)
        if (!rst_n) begin g1 <= 0; g2 <= 0; end
        else        begin g1 <= gate; g2 <= g1; end
    always @(posedge tap or negedge cnt_rst_n)
        if (!cnt_rst_n) cnt <= 16'd0;
        else if (g2)    cnt <= cnt + 16'd1;

    assign data      = byte_sel ? cnt[15:8] : cnt[7:0];
    assign gate_done = done;
endmodule
`default_nettype wire
