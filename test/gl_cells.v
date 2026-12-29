// Models of the standard cells for the gate-level test (make GATES=yes).
// The models that come with the library have no delay, and a ring oscillator without delay stops the
// simulator. The delays here are typical values (1.20 V, 25 C, light load, no wires) from the liberty
// file sg13cmos5l_stdcell_typ_1p20V_25C.lib of the IHP open PDK (Apache-2.0). They let the rings run.
// They are not a prediction of the speed of the real chip.
`timescale 1ns / 1ps
module si_art (); endmodule
module sg13cmos5l_a21o_1 (output X, input A1, input A2, input B1); assign #0.11 X = ((A1 & A2) | B1); endmodule
module sg13cmos5l_a21o_2 (output X, input A1, input A2, input B1); assign #0.128 X = ((A1 & A2) | B1); endmodule
module sg13cmos5l_a21oi_1 (output Y, input A1, input A2, input B1); assign #0.083 Y = ~((A1 & A2) | B1); endmodule
module sg13cmos5l_a21oi_2 (output Y, input A1, input A2, input B1); assign #0.08 Y = ~((A1 & A2) | B1); endmodule
module sg13cmos5l_a221oi_1 (output Y, input A1, input A2, input B1, input B2, input C1); assign #0.131 Y = ~((A1 & A2) | (B1 & B2) | C1); endmodule
module sg13cmos5l_a22oi_1 (output Y, input A1, input A2, input B1, input B2); assign #0.089 Y = ~((A1 & A2) | (B1 & B2)); endmodule
module sg13cmos5l_and2_1 (output X, input A, input B); assign #0.083 X = (A & B); endmodule
module sg13cmos5l_and2_2 (output X, input A, input B); assign #0.101 X = (A & B); endmodule
module sg13cmos5l_and3_1 (output X, input A, input B, input C); assign #0.098 X = (A & B & C); endmodule
module sg13cmos5l_and3_2 (output X, input A, input B, input C); assign #0.12 X = (A & B & C); endmodule
module sg13cmos5l_and4_1 (output X, input A, input B, input C, input D); assign #0.113 X = (A & B & C & D); endmodule
module sg13cmos5l_and4_2 (output X, input A, input B, input C, input D); assign #0.138 X = (A & B & C & D); endmodule
module sg13cmos5l_antennanp (input A); endmodule
module sg13cmos5l_buf_1 (output X, input A); assign #0.072 X = A; endmodule
module sg13cmos5l_buf_16 (output X, input A); assign #0.084 X = A; endmodule
module sg13cmos5l_buf_2 (output X, input A); assign #0.082 X = A; endmodule
module sg13cmos5l_buf_4 (output X, input A); assign #0.091 X = A; endmodule
module sg13cmos5l_buf_8 (output X, input A); assign #0.084 X = A; endmodule
module sg13cmos5l_decap_4 (); endmodule
module sg13cmos5l_decap_8 (); endmodule
module sg13cmos5l_dfrbp_1 (output Q, output Q_N, input CLK, input D, input RESET_B);
    reg r;
    always @(posedge CLK or negedge RESET_B) if (!RESET_B) r <= 1'b0; else r <= D;
    assign #0.2 Q = r;
    assign #0.2 Q_N = ~r;
endmodule
module sg13cmos5l_dfrbp_2 (output Q, output Q_N, input CLK, input D, input RESET_B);
    reg r;
    always @(posedge CLK or negedge RESET_B) if (!RESET_B) r <= 1'b0; else r <= D;
    assign #0.245 Q = r;
    assign #0.245 Q_N = ~r;
endmodule
module sg13cmos5l_dfrbpq_1 (output Q, input CLK, input D, input RESET_B);
    reg r;
    always @(posedge CLK or negedge RESET_B) if (!RESET_B) r <= 1'b0; else r <= D;
    assign #0.176 Q = r;
endmodule
module sg13cmos5l_dfrbpq_2 (output Q, input CLK, input D, input RESET_B);
    reg r;
    always @(posedge CLK or negedge RESET_B) if (!RESET_B) r <= 1'b0; else r <= D;
    assign #0.191 Q = r;
endmodule
module sg13cmos5l_dlygate4sd1_1 (output X, input A); assign #0.146 X = A; endmodule
module sg13cmos5l_dlygate4sd2_1 (output X, input A); assign #0.201 X = A; endmodule
module sg13cmos5l_dlygate4sd3_1 (output X, input A); assign #0.379 X = A; endmodule
module sg13cmos5l_fill_1 (); endmodule
module sg13cmos5l_fill_2 (); endmodule
module sg13cmos5l_fill_4 (); endmodule
module sg13cmos5l_fill_8 (); endmodule
module sg13cmos5l_inv_1 (output Y, input A); assign #0.041 Y = ~(A); endmodule
module sg13cmos5l_inv_16 (output Y, input A); assign #0.041 Y = ~(A); endmodule
module sg13cmos5l_inv_2 (output Y, input A); assign #0.039 Y = ~(A); endmodule
module sg13cmos5l_inv_4 (output Y, input A); assign #0.038 Y = ~(A); endmodule
module sg13cmos5l_inv_8 (output Y, input A); assign #0.038 Y = ~(A); endmodule
module sg13cmos5l_mux2_1 (output X, input A0, input A1, input S); assign #0.113 X = (~S & A0) | (S & A1); endmodule
module sg13cmos5l_mux2_2 (output X, input A0, input A1, input S); assign #0.133 X = (~S & A0) | (S & A1); endmodule
module sg13cmos5l_mux4_1 (output X, input A0, input A1, input A2, input A3, input S0, input S1); assign #0.177 X = (A0 & (~S0 & ~S1)) | (A1 & (S0 & ~S1)) | (A2 & (~S0 & S1)) | (A3 & (S0 & S1)); endmodule
module sg13cmos5l_nand2_1 (output Y, input A, input B); assign #0.054 Y = ~(A & B); endmodule
module sg13cmos5l_nand2_2 (output Y, input A, input B); assign #0.053 Y = ~(A & B); endmodule
module sg13cmos5l_nand2b_1 (output Y, input A_N, input B); assign #0.086 Y = ~(~A_N & B); endmodule
module sg13cmos5l_nand2b_2 (output Y, input A_N, input B); assign #0.106 Y = ~(~A_N & B); endmodule
module sg13cmos5l_nand3_1 (output Y, input A, input B, input C); assign #0.07 Y = ~(A & B & C); endmodule
module sg13cmos5l_nand3b_1 (output Y, input A_N, input B, input C); assign #0.101 Y = ~(~A_N & B & C); endmodule
module sg13cmos5l_nand4_1 (output Y, input A, input B, input C, input D); assign #0.085 Y = ~(A & B & C & D); endmodule
module sg13cmos5l_nor2_1 (output Y, input A, input B); assign #0.065 Y = ~(A | B); endmodule
module sg13cmos5l_nor2_2 (output Y, input A, input B); assign #0.048 Y = ~(A | B); endmodule
module sg13cmos5l_nor2b_1 (output Y, input A, input B_N); assign #0.061 Y = ~(A | ~B_N); endmodule
module sg13cmos5l_nor2b_2 (output Y, input A, input B_N); assign #0.059 Y = ~(A | ~B_N); endmodule
module sg13cmos5l_nor3_1 (output Y, input A, input B, input C); assign #0.096 Y = ~(A | B | C); endmodule
module sg13cmos5l_nor3_2 (output Y, input A, input B, input C); assign #0.093 Y = ~(A | B | C); endmodule
module sg13cmos5l_nor4_1 (output Y, input A, input B, input C, input D); assign #0.129 Y = ~(A | B | C | D); endmodule
module sg13cmos5l_nor4_2 (output Y, input A, input B, input C, input D); assign #0.127 Y = ~(A | B | C | D); endmodule
module sg13cmos5l_o21ai_1 (output Y, input A1, input A2, input B1); assign #0.101 Y = ~((A1 | A2) & B1); endmodule
module sg13cmos5l_or2_1 (output X, input A, input B); assign #0.097 X = (A | B); endmodule
module sg13cmos5l_or2_2 (output X, input A, input B); assign #0.12 X = (A | B); endmodule
module sg13cmos5l_or3_1 (output X, input A, input B, input C); assign #0.124 X = (A | B | C); endmodule
module sg13cmos5l_or3_2 (output X, input A, input B, input C); assign #0.15 X = (A | B | C); endmodule
module sg13cmos5l_or4_1 (output X, input A, input B, input C, input D); assign #0.154 X = (A | B | C | D); endmodule
module sg13cmos5l_or4_2 (output X, input A, input B, input C, input D); assign #0.186 X = (A | B | C | D); endmodule
module sg13cmos5l_slgcp_1 (output GCLK, input CLK, input GATE, input SCE); assign #0.09 GCLK = CLK  &  int_GATE; endmodule
module sg13cmos5l_tiehi (output L_HI); assign L_HI = 1'b1; endmodule
module sg13cmos5l_tielo (output L_LO); assign L_LO = 1'b0; endmodule
module sg13cmos5l_xnor2_1 (output Y, input A, input B); assign #0.101 Y = ~(A^B); endmodule
module sg13cmos5l_xor2_1 (output X, input A, input B); assign #0.114 X = (A^B); endmodule
