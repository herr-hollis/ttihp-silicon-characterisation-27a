// Models of the standard cells for the gate-level test (make GATES=yes).
// The models that come with the library have no delay, and a ring oscillator without delay stops the
// simulator. The delays here are typical values (1.20 V, 25 C) from the liberty file
// sg13cmos5l_stdcell_typ_1p20V_25C.lib of the IHP open PDK (Apache-2.0), written as #(rising output,
// falling output). Load: one gate of the same kind and 1 fF of wire, or 14 fF for the kinds of gates that
// carry a ring signal over a longer wire to the counter. They let the rings run. They are not a
// prediction of the speed of the real chip.
// The two edges need their own delay, because gates in a row make a pulse shorter or longer. A flip-flop
// ignores clock pulses that are shorter than its limit in the same file (0.131 ns low, 0.112 ns high). So
// a ring whose pulses do not reach the counter fails the test.
`timescale 1ns / 1ps
module si_art (); endmodule
module sg13cmos5l_a21o_1 (output X, input A1, input A2, input B1); assign #(0.090, 0.108) X = ((A1 & A2) | B1); endmodule
module sg13cmos5l_a21o_2 (output X, input A1, input A2, input B1); assign #(0.092, 0.129) X = ((A1 & A2) | B1); endmodule
module sg13cmos5l_a21oi_1 (output Y, input A1, input A2, input B1); assign #(0.072, 0.054) Y = ~((A1 & A2) | B1); endmodule
module sg13cmos5l_a21oi_2 (output Y, input A1, input A2, input B1); assign #(0.067, 0.051) Y = ~((A1 & A2) | B1); endmodule
module sg13cmos5l_a221oi_1 (output Y, input A1, input A2, input B1, input B2, input C1); assign #(0.121, 0.066) Y = ~((A1 & A2) | (B1 & B2) | C1); endmodule
module sg13cmos5l_a22oi_1 (output Y, input A1, input A2, input B1, input B2); assign #(0.139, 0.106) Y = ~((A1 & A2) | (B1 & B2)); endmodule
module sg13cmos5l_and2_1 (output X, input A, input B); assign #(0.117, 0.101) X = (A & B); endmodule
module sg13cmos5l_and2_2 (output X, input A, input B); assign #(0.116, 0.101) X = (A & B); endmodule
module sg13cmos5l_and3_1 (output X, input A, input B, input C); assign #(0.150, 0.109) X = (A & B & C); endmodule
module sg13cmos5l_and3_2 (output X, input A, input B, input C); assign #(0.154, 0.108) X = (A & B & C); endmodule
module sg13cmos5l_and4_1 (output X, input A, input B, input C, input D); assign #(0.185, 0.115) X = (A & B & C & D); endmodule
module sg13cmos5l_and4_2 (output X, input A, input B, input C, input D); assign #(0.194, 0.113) X = (A & B & C & D); endmodule
module sg13cmos5l_antennanp (input A); endmodule
module sg13cmos5l_buf_1 (output X, input A); assign #(0.065, 0.067) X = A; endmodule
module sg13cmos5l_buf_16 (output X, input A); assign #(0.070, 0.076) X = A; endmodule
module sg13cmos5l_buf_2 (output X, input A); assign #(0.070, 0.075) X = A; endmodule
module sg13cmos5l_buf_4 (output X, input A); assign #(0.085, 0.075) X = A; endmodule
module sg13cmos5l_buf_8 (output X, input A); assign #(0.070, 0.076) X = A; endmodule
module sg13cmos5l_decap_4 (); endmodule
module sg13cmos5l_decap_8 (); endmodule
module sg13cmos5l_dfrbp_1 (output Q, output Q_N, input CLK, input D, input RESET_B);
    reg r, d;
    realtime fell = 0;
    always @(negedge CLK) fell = $realtime;
    always @(posedge CLK or negedge RESET_B)
        if (!RESET_B) r <= 1'b0;
        else if ($realtime - fell >= 0.131) begin d = D; #0.112 if (CLK & RESET_B) r <= d; end
    assign #0.088 Q = r;
    assign #0.088 Q_N = ~r;
endmodule
module sg13cmos5l_dfrbp_2 (output Q, output Q_N, input CLK, input D, input RESET_B);
    reg r, d;
    realtime fell = 0;
    always @(negedge CLK) fell = $realtime;
    always @(posedge CLK or negedge RESET_B)
        if (!RESET_B) r <= 1'b0;
        else if ($realtime - fell >= 0.131) begin d = D; #0.112 if (CLK & RESET_B) r <= d; end
    assign #0.133 Q = r;
    assign #0.133 Q_N = ~r;
endmodule
module sg13cmos5l_dfrbpq_1 (output Q, input CLK, input D, input RESET_B);
    reg r, d;
    realtime fell = 0;
    always @(negedge CLK) fell = $realtime;
    always @(posedge CLK or negedge RESET_B)
        if (!RESET_B) r <= 1'b0;
        else if ($realtime - fell >= 0.131) begin d = D; #0.112 if (CLK & RESET_B) r <= d; end
    assign #0.064 Q = r;
endmodule
module sg13cmos5l_dfrbpq_2 (output Q, input CLK, input D, input RESET_B);
    reg r, d;
    realtime fell = 0;
    always @(negedge CLK) fell = $realtime;
    always @(posedge CLK or negedge RESET_B)
        if (!RESET_B) r <= 1'b0;
        else if ($realtime - fell >= 0.131) begin d = D; #0.112 if (CLK & RESET_B) r <= d; end
    assign #0.079 Q = r;
endmodule
module sg13cmos5l_dlygate4sd1_1 (output X, input A); assign #(0.129, 0.149) X = A; endmodule
module sg13cmos5l_dlygate4sd2_1 (output X, input A); assign #(0.182, 0.205) X = A; endmodule
module sg13cmos5l_dlygate4sd3_1 (output X, input A); assign #(0.361, 0.376) X = A; endmodule
module sg13cmos5l_fill_1 (); endmodule
module sg13cmos5l_fill_2 (); endmodule
module sg13cmos5l_fill_4 (); endmodule
module sg13cmos5l_fill_8 (); endmodule
module sg13cmos5l_inv_1 (output Y, input A); assign #(0.035, 0.033) Y = ~(A); endmodule
module sg13cmos5l_inv_16 (output Y, input A); assign #(0.032, 0.031) Y = ~(A); endmodule
module sg13cmos5l_inv_2 (output Y, input A); assign #(0.031, 0.030) Y = ~(A); endmodule
module sg13cmos5l_inv_4 (output Y, input A); assign #(0.030, 0.028) Y = ~(A); endmodule
module sg13cmos5l_inv_8 (output Y, input A); assign #(0.029, 0.028) Y = ~(A); endmodule
module sg13cmos5l_mux2_1 (output X, input A0, input A1, input S); assign #(0.107, 0.129) X = (~S & A0) | (S & A1); endmodule
module sg13cmos5l_mux2_2 (output X, input A0, input A1, input S); assign #(0.112, 0.143) X = (~S & A0) | (S & A1); endmodule
module sg13cmos5l_mux4_1 (output X, input A0, input A1, input A2, input A3, input S0, input S1); assign #(0.168, 0.192) X = (A0 & (~S0 & ~S1)) | (A1 & (S0 & ~S1)) | (A2 & (~S0 & S1)) | (A3 & (S0 & S1)); endmodule
module sg13cmos5l_nand2_1 (output Y, input A, input B); assign #(0.040, 0.052) Y = ~(A & B); endmodule
module sg13cmos5l_nand2_2 (output Y, input A, input B); assign #(0.037, 0.050) Y = ~(A & B); endmodule
module sg13cmos5l_nand2b_1 (output Y, input A_N, input B); assign #(0.056, 0.071) Y = ~(~A_N & B); endmodule
module sg13cmos5l_nand2b_2 (output Y, input A_N, input B); assign #(0.061, 0.077) Y = ~(~A_N & B); endmodule
module sg13cmos5l_nand3_1 (output Y, input A, input B, input C); assign #(0.076, 0.139) Y = ~(A & B & C); endmodule
module sg13cmos5l_nand3b_1 (output Y, input A_N, input B, input C); assign #(0.056, 0.090) Y = ~(~A_N & B & C); endmodule
module sg13cmos5l_nand4_1 (output Y, input A, input B, input C, input D); assign #(0.079, 0.184) Y = ~(A & B & C & D); endmodule
module sg13cmos5l_nor2_1 (output Y, input A, input B); assign #(0.063, 0.038) Y = ~(A | B); endmodule
module sg13cmos5l_nor2_2 (output Y, input A, input B); assign #(0.082, 0.047) Y = ~(A | B); endmodule
module sg13cmos5l_nor2b_1 (output Y, input A, input B_N); assign #(0.079, 0.055) Y = ~(A | ~B_N); endmodule
module sg13cmos5l_nor2b_2 (output Y, input A, input B_N); assign #(0.080, 0.060) Y = ~(A | ~B_N); endmodule
module sg13cmos5l_nor3_1 (output Y, input A, input B, input C); assign #(0.191, 0.066) Y = ~(A | B | C); endmodule
module sg13cmos5l_nor3_2 (output Y, input A, input B, input C); assign #(0.126, 0.049) Y = ~(A | B | C); endmodule
module sg13cmos5l_nor4_1 (output Y, input A, input B, input C, input D); assign #(0.142, 0.045) Y = ~(A | B | C | D); endmodule
module sg13cmos5l_nor4_2 (output Y, input A, input B, input C, input D); assign #(0.134, 0.042) Y = ~(A | B | C | D); endmodule
module sg13cmos5l_o21ai_1 (output Y, input A1, input A2, input B1); assign #(0.078, 0.060) Y = ~((A1 | A2) & B1); endmodule
module sg13cmos5l_or2_1 (output X, input A, input B); assign #(0.071, 0.105) X = (A | B); endmodule
module sg13cmos5l_or2_2 (output X, input A, input B); assign #(0.080, 0.131) X = (A | B); endmodule
module sg13cmos5l_or3_1 (output X, input A, input B, input C); assign #(0.079, 0.141) X = (A | B | C); endmodule
module sg13cmos5l_or3_2 (output X, input A, input B, input C); assign #(0.087, 0.172) X = (A | B | C); endmodule
module sg13cmos5l_or4_1 (output X, input A, input B, input C, input D); assign #(0.083, 0.186) X = (A | B | C | D); endmodule
module sg13cmos5l_or4_2 (output X, input A, input B, input C, input D); assign #(0.090, 0.227) X = (A | B | C | D); endmodule
module sg13cmos5l_slgcp_1 (output GCLK, input CLK, input GATE, input SCE); assign #0.09 GCLK = CLK  &  int_GATE; endmodule
module sg13cmos5l_tiehi (output L_HI); assign L_HI = 1'b1; endmodule
module sg13cmos5l_tielo (output L_LO); assign L_LO = 1'b0; endmodule
module sg13cmos5l_xnor2_1 (output Y, input A, input B); assign #(0.093, 0.086) Y = ~(A^B); endmodule
module sg13cmos5l_xor2_1 (output X, input A, input B); assign #(0.103, 0.086) X = (A^B); endmodule
