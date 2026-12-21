`timescale 1ns/1ps
// Exhaustive functional check of the adders used in the oscillator loops (zero-delay model).
module tb_adders;
    reg  [7:0] a, b; reg cin;
    wire [7:0] s_rc, s_sk, s_ks, s_bk; wire c_rc, c_sk, c_ks, c_bk;
    reg  [15:0] a16, b16; wire [15:0] s16; wire c16;
    adder_ripple #(.N(8)) u_rc (.a(a), .b(b), .cin(cin), .sum(s_rc), .cout(c_rc));
    adder_skip8 u_sk (.a(a), .b(b), .cin(cin), .sum(s_sk), .cout(c_sk));
    adder_ks8   u_ks (.a(a), .b(b), .cin(cin), .sum(s_ks), .cout(c_ks));
    adder_bk8   u_bk (.a(a), .b(b), .cin(cin), .sum(s_bk), .cout(c_bk));
    adder_ripple #(.N(16)) u_r16 (.a(a16), .b(b16), .cin(cin), .sum(s16), .cout(c16));
    integer i, errs, k;
    reg [8:0] exp9; reg [16:0] exp17;
    initial begin
        errs = 0;
        for (i = 0; i < 131072; i = i + 1) begin
            {cin, a, b} = i[16:0];
            #1;
            exp9 = a + b + cin;
            if ({c_rc, s_rc} !== exp9) begin errs = errs + 1; if (errs < 5) $display("RIPPLE8 FAIL %h %h %b", a, b, cin); end
            if ({c_sk, s_sk} !== exp9) begin errs = errs + 1; if (errs < 5) $display("SKIP8 FAIL %h %h %b", a, b, cin); end
            if ({c_ks, s_ks} !== exp9) begin errs = errs + 1; if (errs < 5) $display("KS8 FAIL %h %h %b", a, b, cin); end
            if ({c_bk, s_bk} !== exp9) begin errs = errs + 1; if (errs < 5) $display("BK8 FAIL %h %h %b", a, b, cin); end
        end
        for (k = 0; k < 200000; k = k + 1) begin
            a16 = $random; b16 = $random; cin = $random;
            #1;
            exp17 = a16 + b16 + cin;
            if ({c16, s16} !== exp17) begin errs = errs + 1; if (errs < 5) $display("RIPPLE16 FAIL %h %h %b", a16, b16, cin); end
        end
        // corner cases for 16-bit: all ones plus one
        a16 = 16'hffff; b16 = 16'h0000; cin = 1; #1;
        if ({c16, s16} !== 17'h10000) errs = errs + 1;
        $display("ADDER CHECK: %0d errors over 131072 exhaustive 8-bit vectors x 4 adders + 200000 random 16-bit vectors", errs);
        $finish;
    end
endmodule
