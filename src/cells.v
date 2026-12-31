/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 *
 * Gate wrappers. Every gate of an oscillator sits in its own module with its own hierarchy, so
 * synthesis cannot merge or remove the loops. The library cell inside each wrapper is named, so a
 * new tool version cannot change the rings: they are the cells of the simulations in docs/info.md.
 *
 * The delays are for simulation only (COCOTB_SIM). They are a simple model, NOT silicon numbers.
 * In simulation every delay is multiplied by tb.slow, which the supply model in test/tb.v changes
 * when the rings draw current: that is how the tests can see a supply dip.
 */

`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNUSEDPARAM */

`ifdef COCOTB_SIM
`timescale 1ns/1fs
`define SIM_D(d) #((d)*tb.slow)
`define SIM_RF(r,f) #((r)*tb.slow, (f)*tb.slow)
`else
`define SIM_D(d)
`define SIM_RF(r,f)
`endif

(* keep_hierarchy *)
module ro_inv
`ifdef COCOTB_SIM
    #(parameter integer PM = 1000)      // simulation only: delay in per mille, so rings can differ in speed
`endif
    (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.0265 * PM / 1000.0) Y = ~A;
`else
    sg13cmos5l_inv_2 u (.A(A), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_buf (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.045) Y = A;
`else
    sg13cmos5l_buf_1 u (.A(A), .X(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_nand2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.0265) Y = ~(A & B);
`else
    sg13cmos5l_nand2_2 u (.A(A), .B(B), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_nand3 (input wire A, input wire B, input wire C, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.032) Y = ~(A & B & C);
`else
    sg13cmos5l_nand3_1 u (.A(A), .B(B), .C(C), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_nand4 (input wire A, input wire B, input wire C, input wire D, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.04) Y = ~(A & B & C & D);
`else
    sg13cmos5l_nand4_1 u (.A(A), .B(B), .C(C), .D(D), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_nor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.0265) Y = ~(A | B);
`else
    sg13cmos5l_nor2_2 u (.A(A), .B(B), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_nor3 (input wire A, input wire B, input wire C, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.04) Y = ~(A | B | C);
`else
    sg13cmos5l_nor3_2 u (.A(A), .B(B), .C(C), .Y(Y));
`endif
endmodule

// OR-AND-INVERT: Y = ~((A1 | A2) & B1)
(* keep_hierarchy *)
module ro_oai21 (input wire A1, input wire A2, input wire B1, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.03) Y = ~((A1 | A2) & B1);
`else
    sg13cmos5l_o21ai_1 u (.A1(A1), .A2(A2), .B1(B1), .Y(Y));
`endif
endmodule

// AND-OR-INVERT: Y = ~((A1 & A2) | B1)
(* keep_hierarchy *)
module ro_aoi21 (input wire A1, input wire A2, input wire B1, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.03) Y = ~((A1 & A2) | B1);
`else
    sg13cmos5l_a21oi_2 u (.A1(A1), .A2(A2), .B1(B1), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_a22oi (input wire A1, input wire A2, input wire B1, input wire B2, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_RF(0.055, 0.025) Y = ~((A1 & A2) | (B1 & B2));
`else
    sg13cmos5l_a22oi_1 u (.A1(A1), .A2(A2), .B1(B1), .B2(B2), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_xor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.05) Y = A ^ B;
`else
    sg13cmos5l_xor2_1 u (.A(A), .B(B), .X(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_xnor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.05) Y = ~(A ^ B);
`else
    sg13cmos5l_xnor2_1 u (.A(A), .B(B), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_and2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_RF(0.047, 0.033) Y = A & B;
`else
    sg13cmos5l_and2_1 u (.A(A), .B(B), .X(Y));
`endif
endmodule

// AND gates of the read-out. Their output rises later than it falls, which makes pulses shorter. The tests must
// see that, so the simulation gives the two edges their own delay (difference as in the library's timing file).
(* keep_hierarchy *)
module ro_and3 (input wire A, input wire B, input wire C, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_RF(0.080, 0.043) Y = A & B & C;
`else
    sg13cmos5l_and3_1 u (.A(A), .B(B), .C(C), .X(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_and4 (input wire A, input wire B, input wire C, input wire D, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_RF(0.115, 0.050) Y = A & B & C & D;
`else
    sg13cmos5l_and4_1 u (.A(A), .B(B), .C(C), .D(D), .X(Y));
`endif
endmodule

// AND-OR: Y = (A1 & A2) | B1 (the prefix operator of lookahead adders)
(* keep_hierarchy *)
module ro_ao21 (input wire A1, input wire A2, input wire B1, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.05) Y = (A1 & A2) | B1;
`else
    sg13cmos5l_a21o_1 u (.A1(A1), .A2(A2), .B1(B1), .X(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_mux2 (input wire s, input wire d0, input wire d1, output wire y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.04) y = s ? d1 : d0;
`else
    sg13cmos5l_mux2_1 u (.A0(d0), .A1(d1), .S(s), .X(y));
`endif
endmodule

// Full adder, kept as one block so constant inputs outside it are not folded in
(* keep_hierarchy *)
module ro_fa (input wire a, input wire b, input wire cin, output wire sum, output wire cout);
    assign `SIM_D(0.06) sum  = a ^ b ^ cin;
    assign `SIM_D(0.06) cout = (a & b) | (cin & (a ^ b));
endmodule

// Inverters for the drive-strength rings: the library cells inv_1, inv_4 and inv_8
(* keep_hierarchy *)
module ro_inv_x1 (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.032) Y = ~A;
`else
    sg13cmos5l_inv_1 u (.A(A), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_inv_x4 (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.0265) Y = ~A;
`else
    sg13cmos5l_inv_4 u (.A(A), .Y(Y));
`endif
endmodule

(* keep_hierarchy *)
module ro_inv_x8 (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign `SIM_D(0.0245) Y = ~A;
`else
    sg13cmos5l_inv_8 u (.A(A), .Y(Y));
`endif
endmodule

// One step of the delay line: the library delay cell, about 0.4 ns (typical, light load, from the
// library timing file)
(* keep_hierarchy *)
module ro_dly (input wire A, output wire X);
`ifdef COCOTB_SIM
    assign `SIM_D(0.4) X = A;
`else
    sg13cmos5l_dlygate4sd3_1 u (.A(A), .X(X));
`endif
endmodule

// Shared constants. A constant written as 1'b1 costs one tie cell per gate input after placement:
// 541 tie cells, 16 % of all logic, in the previous version. One tie cell and one inverter can
// drive all constant inputs of a loop instead.
(* keep_hierarchy *)
module ro_const (output wire hi, output wire lo);
`ifdef COCOTB_SIM
    assign hi = 1'b1;
    assign lo = 1'b0;
`else
    wire tl, th;
    sg13cmos5l_tielo u_tl (.L_LO(tl));
    sg13cmos5l_tiehi u_th (.L_HI(th));
    sg13cmos5l_inv_2 u_hi (.A(tl), .Y(hi));
    sg13cmos5l_inv_2 u_lo (.A(th), .Y(lo));
`endif
endmodule

// Divide-by-2 stage: the library flip-flop with its inverted output fed back
(* keep_hierarchy *)
module ro_tff (input wire clk, input wire rst_n, output wire q, output wire qn);
`ifdef COCOTB_SIM
    // like the library cell it ignores clock pulses that are too short (limits from the timing file)
    reg r;
    realtime fell = 0;
    always @(negedge clk) fell = $realtime;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) r <= 1'b0;
        else if ($realtime - fell >= 0.131) #0.112 if (clk & rst_n) r <= ~r;
    assign `SIM_D(0.04) q  = r;
    assign `SIM_D(0.04) qn = ~r;
`else
    sg13cmos5l_dfrbp_1 u (.CLK(clk), .D(qn), .RESET_B(rst_n), .Q(q), .Q_N(qn));
`endif
endmodule

// The same stage with an enable: it only divides while en = 1
(* keep_hierarchy *)
module ro_tffe (input wire clk, input wire rst_n, input wire en, output wire q, output wire qn);
`ifdef COCOTB_SIM
    reg r;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) r <= 1'b0; else if (en) r <= ~r;
    assign `SIM_D(0.15) q  = r;
    assign `SIM_D(0.15) qn = ~r;
`else
    wire d;
    sg13cmos5l_xor2_1  x (.A(q), .B(en), .X(d));
    sg13cmos5l_dfrbp_1 u (.CLK(clk), .D(d), .RESET_B(rst_n), .Q(q), .Q_N(qn));
`endif
endmodule
`default_nettype wire
