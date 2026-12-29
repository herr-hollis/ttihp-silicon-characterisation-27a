/*
 * Copyright (c) 2026 Hollis Francis
 * SPDX-License-Identifier: Apache-2.0
 *
 * A chip that measures its own gates and its own power supply.
 *
 *  - osc_bank    92 ring oscillators and adder loops. One is measured at a time and only that one
 *                runs, unless the crowd is switched on.
 *  - crowd       64 rings with the same gates. One at a time they show the effect of wiring and of
 *                random differences between transistors. Together they load
 *                the supply, in steps of 8 rings. A switchable link between neighbours pulls them into step.
 *  - counter     counts the selected ring over 65,536 clock cycles, or only during one chosen clock
 *                cycle out of every 32 (scope mode).
 *  - delay line  shifts the moment the crowd starts by about 0.4 ns per step, so scope mode can
 *                trace the supply droop on a much finer grid than the clock.
 *  - path test   sends an edge through the same delay line and checks that it arrives within one
 *                clock period. A second, slightly longer path gives an early warning, and the reflex
 *                then gives the real path a little more time.
 */

`default_nettype none
/* verilator lint_off DECLFILENAME */
/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNUSEDSIGNAL */

// ---------------------------------------------------------------- oscillator bank
//  sel   0-63: crowd rings (all alike: NAND2, link gate and 9 inverters)
//  sel  64: 5-stage inverter ring     65: 21 stages          66: 41 stages
//       67: NAND2     68: NOR2        69: NAND3   70: AOI21  71: XOR2     72: buffer
//       73: fanout 3  74: NAND4       75: NOR3    76: MUX2   77: XNOR2    78: A22OI  79: AND2
//       80: inv_1     81: inv_4       82: inv_8
//       83: ripple 8  84: carry-select 8          85: ripple 16           86: carry-skip 8
//       87: Brent-Kung 8              88: Kogge-Stone 8
//       89: the delay line, closed into a ring (calibrates its steps)
//       90: Kogge-Stone 16            91: 11-stage inverter ring (NAND2 + 10 inverters), the reference ring
//  sel 92-127: nothing runs, the count stays 0
module osc_bank (
    input  wire       on,          // 0: no ring is selected
    input  wire [6:0] sel,
    input  wire       load,        // 1: the crowd (as set by level) and the heavy load run
    input  wire [3:0] level,       // crowd size in groups of 8 rings, 0 to 8
    input  wire       heavy,       // 1: the heavy load rings run together with the crowd
    input  wire       link,        // 1: every crowd ring is linked to its neighbour
    input  wire       line_out,    // output of the delay line
    output wire       line_sel,    // 1: the delay line is the selected oscillator
    output wire       osc          // the selected ring; rests at 0
);
    // one-hot select from two small decoders: s[i] = 1 only for the selected slot
    wire [7:0]  lo_n;
    wire [11:0] hi_n;
    wire [95:0] s;
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_lo
            localparam [2:0] I = i;
            assign lo_n[i] = ~(sel[2:0] == I);
        end
        for (i = 0; i < 12; i = i + 1) begin : g_hi
            localparam [3:0] I = i;
            assign hi_n[i] = ~(on & (sel[6:3] == I));
        end
        for (i = 0; i < 96; i = i + 1) begin : g_s
            assign s[i] = ~(lo_n[i % 8] | hi_n[i / 8]);
        end
    endgenerate
    assign line_sel = s[89];

    // ---- crowd: 8 groups of 8 rings ----
    wire [63:0] c;                 // raw ring outputs
    wire [63:0] c0;                // node 0 of every ring, for the link to the next one
    wire        link_n = ~link;
    wire [31:0] p;                 // two rings per gate, only the selected ring passes
    genvar g, k;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_grp
            localparam [3:0] G = g;
            wire grp;
            assign grp = load & (level > G);
            for (k = 0; k < 8; k = k + 1) begin : g_ring
                ring_link
`ifdef COCOTB_SIM
                    #(.ID(8*g+k))
`endif
                    u (.en(s[8*g+k] | grp), .link_n(link_n), .nb(c0[(8*g+k+63)%64]), .n0(c0[8*g+k]), .out(c[8*g+k]));
            end
            for (k = 0; k < 4; k = k + 1) begin : g_pick
                (* keep *) ro_a22oi u (.A1(c[8*g+2*k]),   .A2(s[8*g+2*k]),
                                       .B1(c[8*g+2*k+1]), .B2(s[8*g+2*k+1]), .Y(p[4*g+k]));
            end
        end
    endgenerate

    // ---- heavy load ----
    wire heavy_en = load & heavy;
    generate
        for (k = 0; k < 8; k = k + 1) begin : g_heavy
            (* keep *) ring_heavy u (.en(heavy_en));
        end
    endgenerate

    // ---- everything that is not in the crowd ----
    wire [27:0] r;                 // r[j] is slot 64 + j
    ring_inv #(.N(5))  u_r5  (.en(s[64]), .out(r[0]));
    ring_inv #(.N(21)) u_r21 (.en(s[65]), .out(r[1]));
    ring_inv #(.N(41)) u_r41 (.en(s[66]), .out(r[2]));
    generate
        for (k = 0; k < 6; k = k + 1) begin : g_cell      // slots 67-72
            ring_cell #(.KIND(k)) u (.en(s[67+k]), .out(r[3+k]));
        end
        for (k = 6; k < 12; k = k + 1) begin : g_cell2    // slots 74-79
            ring_cell #(.KIND(k)) u (.en(s[68+k]), .out(r[4+k]));
        end
    endgenerate
    ring_fo3 u_fo3 (.en(s[73]), .out(r[9]));
    ring_drive #(.DRIVE(1)) u_d1 (.en(s[80]), .out(r[16]));
    ring_drive #(.DRIVE(4)) u_d4 (.en(s[81]), .out(r[17]));
    ring_drive #(.DRIVE(8)) u_d8 (.en(s[82]), .out(r[18]));
    adder_loop_ripple       u_arc  (.en(s[83]), .out(r[19]));
    adder_loop_select       u_acs  (.en(s[84]), .out(r[20]));
    adder_loop #(.KIND(0))  u_ar16 (.en(s[85]), .out(r[21]));
    adder_loop #(.KIND(1))  u_ask  (.en(s[86]), .out(r[22]));
    adder_loop #(.KIND(2))  u_abk  (.en(s[87]), .out(r[23]));
    adder_loop #(.KIND(3))  u_aks  (.en(s[88]), .out(r[24]));
    (* keep *) ro_nand2     u_line (.A(line_out), .B(s[89]), .Y(r[25]));
    adder_loop #(.KIND(4))  u_ak16 (.en(s[90]), .out(r[26]));
    ring_inv #(.N(11))      u_r11  (.en(s[91]), .out(r[27]));

    // ---- read-out tree: every input rests at 1, so the tree passes the one that moves ----
    wire hi, lo;
    ro_const u_c (.hi(hi), .lo(lo));
    wire [59:0] a;
    assign a = {hi, r[27:1], p};
    wire [14:0] t1;                        // rest at 0
    wire [4:0]  t2;                        // rest at 1
    wire        t3a, t3b;                  // rest at 0
    wire        t4;                        // rests at 1
    generate
        for (i = 0; i < 15; i = i + 1) begin : g_t1
            (* keep *) ro_nand4 u (.A(a[4*i]), .B(a[4*i+1]), .C(a[4*i+2]), .D(a[4*i+3]), .Y(t1[i]));
        end
        for (i = 0; i < 5; i = i + 1) begin : g_t2
            (* keep *) ro_nor3 u (.A(t1[3*i]), .B(t1[3*i+1]), .C(t1[3*i+2]), .Y(t2[i]));
        end
    endgenerate
    (* keep *) ro_nand3 u_t3a (.A(t2[0]), .B(t2[1]), .C(t2[2]), .Y(t3a));
    (* keep *) ro_nand2 u_t3b (.A(t2[3]), .B(t2[4]), .Y(t3b));
    (* keep *) ro_nor2  u_t4  (.A(t3a), .B(t3b), .Y(t4));
    // the fastest ring (5 stages) joins at the last gate, so it passes only one NAND2
    (* keep *) ro_nand2 u_t5  (.A(t4), .B(r[0]), .Y(osc));
endmodule

// ---------------------------------------------------------------- path test and reflex
// clk is divided by 2 (c2), so launch and capture are exactly one clock period apart whatever the
// duty cycle is. An edge is launched on the rising edge of c2, runs through the delay line and is
// captured one clock period later.
//  miss: the edge came too late.
//  The early-warning path is one delay step longer, so it fails first. With reflex = 1 a warning
//  makes the next captures wait three delay steps longer, until the warning stops.
module path_test (
    input  wire c2,
    input  wire rst_n,
    input  wire reflex,
    output reg  launch,            // drives the delay line
    input  wire arrive,            // output of the delay line
    output reg  miss
);
    // delayed copies of c2
    wire [4:0] d;
    assign d[0] = c2;
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_d
            (* keep *) ro_dly u (.A(d[i]), .X(d[i+1]));
        end
    endgenerate

    // capture clock: rises when c2 falls, or three steps later when late = 1
    reg  late, warn;
    wire cm, cap_clk, can_clk, arrive_can;
    (* keep *) ro_mux2 u_cm (.s(late), .d0(c2), .d1(d[3]), .y(cm));
    (* keep *) ro_inv  u_ci (.A(cm), .Y(cap_clk));
    (* keep *) ro_inv  u_cc (.A(c2), .Y(can_clk));
    (* keep *) ro_dly  u_cd (.A(arrive), .X(arrive_can));

    reg cap, can;
    always @(posedge cap_clk or negedge rst_n) if (!rst_n) cap <= 1'b0; else cap <= arrive;
    always @(posedge can_clk or negedge rst_n) if (!rst_n) can <= 1'b0; else can <= arrive_can;

    // the verdict is taken at the next launch, before launch changes
    always @(posedge c2 or negedge rst_n)
        if (!rst_n) begin
            launch <= 1'b0; miss <= 1'b0; warn <= 1'b0;
        end else begin
            launch <= ~launch;
            miss   <= cap ^ launch;
            warn   <= (can ^ launch) & reflex;
        end
    // late changes only while both possible capture clocks are low, so the capture clock is clean
    always @(posedge d[4] or negedge rst_n) if (!rst_n) late <= 1'b0; else late <= warn;
endmodule

// ---------------------------------------------------------------- top of the core
// Registers (write: put addr and din, then raise wr):
//  0: [7] on      [6:0] sel          ring to measure
//  1: [7] pulse   [6] free   [5] link   [4] heavy   [3:0] level
//        pulse 0: the crowd runs all the time      1: 16 clock cycles off, 16 on, during a measurement
//        free  1: the counter never stops (sound and external frequency counters)
//        link  1: neighbouring crowd rings are linked and run in step
//  2: [7] reflex  [6] path   [5:0] tap
//        path  0: the delay line delays the start of the crowd (scope)
//              1: the delay line is the path under test and only misses are counted
//  3: [7] win     [6:5] -    [4:0] k
//        win   0: count during the whole gate      1: only during clock cycle k of every 32
//  4-7: start a measurement
// Read (data shows it as long as addr is held): 0 count[7:0]  1 count[15:8]  2 count[23:16]  3 ID (0x53)
module si_core #(parameter GATE_BITS = 16, parameter WARM_BITS = 10) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] din,
    input  wire [2:0] addr,
    input  wire       wr,
    output reg  [7:0] data,
    output reg        done,        // 1: the measurement has finished
    output wire       osc_mon,     // selected ring divided by 256 (always in free mode)
    output wire       audio,       // selected ring divided by 2^21: an audible tone in free mode
    output wire       miss         // path test: the last edge came too late
);
    // ---- registers, clocked by the write strobe ----
    reg [6:0] sel;
    reg       on, pulse, free, link, heavy, reflex, path, wmode, go_t;
    reg [3:0] level;
    reg [5:0] tap;
    reg [4:0] k;
    wire w0  = wr & (addr == 3'd0);
    wire w1  = wr & (addr == 3'd1);
    wire w2  = wr & (addr == 3'd2);
    wire w3  = wr & (addr == 3'd3);
    wire wgo = wr & addr[2];
    always @(posedge w0 or negedge rst_n)
        if (!rst_n) {on, sel} <= 8'd0; else {on, sel} <= din;
    always @(posedge w1 or negedge rst_n)
        if (!rst_n) {pulse, free, link, heavy, level} <= 8'd0; else {pulse, free, link, heavy, level} <= din;
    always @(posedge w2 or negedge rst_n)
        if (!rst_n) {reflex, path, tap} <= 8'd0; else {reflex, path, tap} <= din;
    always @(posedge w3 or negedge rst_n)
        if (!rst_n) {wmode, k} <= 6'd0; else {wmode, k} <= {din[7], din[4:0]};
    always @(posedge wgo or negedge rst_n)
        if (!rst_n) go_t <= 1'b0; else go_t <= ~go_t;

    // ---- measurement sequence (clk domain) ----
    // warm up 2^WARM_BITS cycles (counter held at 0), gate 2^GATE_BITS cycles, settle 64 cycles
    localparam IDLE = 2'd0, WARM = 2'd1, GATE = 2'd2, SETTLE = 2'd3;
    reg [1:0]  st;
    reg [15:0] t;
    reg [2:0]  go_s;
    reg        clr;
    wire       go   = go_s[2] ^ go_s[1];
    wire       last = (st == WARM) ? &t[WARM_BITS-1:0] : (st == GATE) ? &t[GATE_BITS-1:0] : &t[5:0];
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            go_s <= 3'd0; st <= IDLE; t <= 16'd0; clr <= 1'b0; done <= 1'b0;
        end else begin
            go_s <= {go_s[1:0], go_t};
            t    <= t + 16'd1;
            clr  <= (st == WARM);
            if (go) begin
                st <= WARM; t <= 16'd0; done <= 1'b0;
            end else if (st == IDLE) begin
                t <= 16'd0;
            end else if (last) begin
                st <= st + 2'd1;                   // WARM, GATE, SETTLE, IDLE
                t  <= 16'd0;
                if (st == SETTLE) done <= 1'b1;
            end
        end

    // The crowd and the counting window both come from flip-flops on the same clock edge:
    // window k = 16 opens on the edge on which the crowd is told to start.
    reg load_src, win, c2;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            load_src <= 1'b0; win <= 1'b0; c2 <= 1'b0;
        end else begin
            load_src <= pulse ? ((st != IDLE) & t[4]) : 1'b1;
            win      <= free | ((st == GATE) & (~wmode | (t[4:0] == k)) & (~path | miss));
            c2       <= path & (st != IDLE) & ~t[0];
        end

    // ---- delay line and its three sources ----
    wire line_sel, line_in, line_out, fb, m0, launch, load;
    (* keep *) ro_nand2 u_fb (.A(line_sel), .B(line_out), .Y(fb));
    (* keep *) ro_mux2  u_m0 (.s(line_sel), .d0(load_src), .d1(fb),     .y(m0));
    (* keep *) ro_mux2  u_m1 (.s(path),     .d0(m0),       .d1(launch), .y(line_in));
    delay_line u_line (.in(line_in), .tap(tap), .out(line_out));
    (* keep *) ro_mux2  u_m2 (.s(path | line_sel), .d0(line_out), .d1(load_src), .y(load));

    path_test u_path (.c2(c2), .rst_n(rst_n), .reflex(reflex), .launch(launch), .arrive(line_out), .miss(miss));

    // ---- oscillators ----
    wire osc;
    osc_bank u_bank (.on(on), .sel(sel), .load(load), .level(level), .heavy(heavy), .link(link),
                     .line_out(line_out), .line_sel(line_sel), .osc(osc));

    // ---- counter: divide by 2, then count while the window is open ----
    // The window is taken over by two flip-flops in the ring's own time, so exactly the ring edges
    // that fall inside the window are counted.
    wire q0, q0_n;
    (* keep *) ro_tff u_pre (.clk(osc), .rst_n(rst_n), .q(q0), .qn(q0_n));
    wire cnt_rst_n = rst_n & ~clr;
    reg g1, g2;
    always @(posedge q0 or negedge cnt_rst_n)
        if (!cnt_rst_n) {g2, g1} <= 2'b00; else {g2, g1} <= {g1, win};
    wire [23:0] cnt, cnt_n;
    (* keep *) ro_tffe u_b0 (.clk(q0), .rst_n(cnt_rst_n), .en(g2), .q(cnt[0]), .qn(cnt_n[0]));
    genvar i;
    generate
        for (i = 1; i < 24; i = i + 1) begin : g_cnt
            (* keep *) ro_tff u_b (.clk(cnt_n[i-1]), .rst_n(cnt_rst_n), .q(cnt[i]), .qn(cnt_n[i]));
        end
    endgenerate
    assign osc_mon = cnt[6];
    assign audio   = cnt[19];

    always @(*)
        case (addr[1:0])
            2'd0:    data = cnt[7:0];
            2'd1:    data = cnt[15:8];
            2'd2:    data = cnt[23:16];
            default: data = 8'h53;
        endcase
endmodule
`default_nettype wire
