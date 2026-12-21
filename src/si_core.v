`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */
`ifdef COCOTB_SIM
`timescale 1ns/1fs
`endif
// Silicon Characterisation Project, version 1 (pre-silicon).
// A bank of 23 selectable oscillators shares one divider and one gated counter.
// Every gate is a tiny wrapper module with its own hierarchy, so synthesis cannot
// merge, resize or constant-fold the loops. The #delays are simulation-only
// (compiled under COCOTB_SIM) and are NOT silicon numbers.

(* keep_hierarchy *)
module ro_inv (input wire A, output wire Y);
`ifdef COCOTB_SIM
    assign #0.0265 Y = ~A;
`else
    assign Y = ~A;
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
module ro_nor2 (input wire A, input wire B, output wire Y);
`ifdef COCOTB_SIM
    assign #0.0265 Y = ~(A | B);
`else
    assign Y = ~(A | B);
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
                // enable on stage 0 only (other stages: second input tied high)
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

// 8-bit ripple-carry adder in a loop: a = 11111111, b = 0 so a carry at cin runs
// through every bit; NAND(en, cout) feeds it back to cin, one inversion in the loop.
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

// 8-bit carry-select adder in a loop: low 4 bits ripple, high 4 bits computed for
// carry-in 0 and 1, and a mux picks one using the carry out of the low half.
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

// The oscillator bank. osc_sel picks one output (0 when the slot is unused).
// 0: ring 11 inv      1-16: 16 identical rings (mismatch array)
// 17: ring 5          18: ring 21         19: ring 11 NAND2   20: ring 11 NOR2
// 21: ripple adder loop   22: carry-select adder loop   23-31: off (0)
module osc_bank (
    input  wire       en,
    input  wire [4:0] osc_sel,
    output wire       sel_out
);
    wire dis = ~en;
    wire [31:0] o;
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
    assign o[31:23] = 9'b0;
    assign sel_out = o[osc_sel];
endmodule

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

module si_core #(parameter GATE_CYCLES = 65536) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       ring_en,
    input  wire       gate_start,   // rising edge starts a measurement
    input  wire [1:0] div_sel,      // 0:/64 1:/256 2:/1024 3:/4096
    input  wire       byte_sel,     // 0: count[7:0]  1: count[15:8]
    input  wire [4:0] osc_sel,      // which oscillator is measured
    output wire [7:0] data,
    output wire       gate_done,
    output wire       div_out,
    output wire       jit_bit       // oscillator 0 sampled on each div_out rising edge
);
    wire osc_out;
    osc_bank u_bank (.en(ring_en), .osc_sel(osc_sel), .sel_out(osc_out));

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

    // jitter / entropy sampler: oscillator 0 captured by the divided selected oscillator
    wire osc0_tap;
    assign osc0_tap = u_bank.o[0];
    reg jit;
    always @(posedge tap or negedge rst_n)
        if (!rst_n) jit <= 1'b0; else jit <= osc0_tap;
    assign jit_bit = jit;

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
