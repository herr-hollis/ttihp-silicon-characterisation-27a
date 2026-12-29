#!/usr/bin/env python3
"""Transistor-level check of the ideas behind the chip. SIMULATION ONLY (ngspice, IHP sg13cmos5l kit).

It answers five questions before the chip is frozen:
  1 switch   how much voltage does the tile lose in the power switch that feeds it?
  2 current  how much current does one crowd ring draw, and one heavy ring?
  3 readout  do the fastest rings get through the read-out gates and the first divider?
  4 crowd    how far does the supply dip when the crowd starts, does a sensor ring follow the dip,
             and do the rings pull each other into step through the shared supply alone?
  5 link     do the rings run at one common speed when the link gates are switched on?

Run inside IIC-OSIC-TOOLS, after `iic-pdk ihp-sg13cmos5l`:
  python3 supply_sim.py --quick     # questions 1 to 3
  python3 supply_sim.py             # all five
The answers are printed and written to results_supply.txt. Finished runs are kept in supply_work/.

What is real: the transistor models, the library cells and the size of the power switch (PMOS,
1912.5 um wide, 0.2 um long, from the public tt-multiplexer repository, tt_pg_1v5_ll_1).
What is assumed: 4 fF of wiring per ring node (then checked against the layout simulation), 20 pF of
capacitance on the tile, and 1 nH, 0.3 ohm and 1 nF for the package and the rest of the chip.
Questions 4 and 5 use 8 rings in place of 64 and a supply that is 8 times weaker, so the dip is the same.
"""
import concurrent.futures as cf
import os
import re
import subprocess
import sys
import time

PDK = os.environ.get("PDK_ROOT", "/foss/pdks") + "/ihp-sg13cmos5l"
LIB = os.environ.get("PVT_LIB", PDK + "/libs.tech/ngspice/models/cornerMOSlv.lib")
STD = os.environ.get("PVT_STDCELL", PDK + "/libs.ref/sg13cmos5l_stdcell/spice/sg13cmos5l_stdcell.spice")
NGSPICE = os.environ.get("NGSPICE", "ngspice")
WORK = "supply_work"
ENV = dict(os.environ, OMP_NUM_THREADS="1", OMP_WAIT_POLICY="PASSIVE")
LAYOUT_GHZ = 1.425          # INV-11, typical, 1.20 V, 27 C: simulated with the extracted layout of the previous version
                            # (1.265), scaled for the shorter wires of the hand-placed rings
C_NODE = 4.0                # fF of wiring per ring node, first guess
C_FAST = 4.4                # more wiring per node of the fastest ring: its gates are set apart on purpose
C_TREE = 8.0                # fF of wiring per node of the read-out gates
SWITCH = "sg13_lv_pmos w=1912.5u l=0.2u ng=255 m=1"
SWITCH_8 = "sg13_lv_pmos w=240u l=0.2u ng=32 m=1"          # one eighth
# mismatch of the 8 crowd rings, in units of its standard deviation: evenly spaced parts of a bell curve
QUANTILES = [-0.16, 0.89, -1.53, 0.49, -0.49, 1.53, 0.16, -0.89]
# the rings have the same gates but not quite the same wires: extra fF of 8 typical crowd rings against the
# shortest one, extracted from a test layout with hand-placed rings
WIRE = [1.2, 2.7, 0.3, 1.4, 0.5, 1.7, 0.8, 1.0]
OUT = []


def say(text=""):
    print(text, flush=True)
    OUT.append(text)


def spice(name, corner, temp, body, control):
    """Write and run one netlist, return the text ngspice printed."""
    os.makedirs(WORK, exist_ok=True)
    path = "%s/%s.cir" % (WORK, name)
    open(path, "w").write("\n".join(
        ["* %s  SIMULATION" % name, ".lib %s %s" % (LIB, corner), ".include %s" % STD, "Vgnd VSS 0 0"]
        + body + [".control", "set num_threads=1", "set temp = %d" % temp] + control + [".endc", ".end", ""]))
    r = subprocess.run([NGSPICE, "-b", path], capture_output=True, text=True, env=ENV)
    text = r.stdout + r.stderr
    open("%s/%s.log" % (WORK, name), "w").write(text)
    return text


def values(name, text, n):
    """The numbers of the RES line."""
    m = re.search(r"^RES (.*)$", text, re.M)
    try:
        v = [float(x) for x in m.group(1).split()]
        assert len(v) == n
        return v
    except (AttributeError, ValueError, AssertionError):
        sys.exit("%s did not finish. The simulator said:\n%s" % (name, text[-2500:]))


def ring(tag, stages, cell, supply, enable, c_node, extra=0.0, link=None):
    """NAND2 enable stage and stages-1 inverters. Node tag_0 is the NAND2 output.
    link = (node of the neighbour, link_n): stage 1 is the OR-AND-INVERT link gate of a crowd ring."""
    n = ["%s_%d" % (tag, i) for i in range(stages)]
    b = ["X%s_g0 %s %s %s %s VSS sg13cmos5l_nand2_2" % (tag, n[0], enable, n[-1], supply)]
    b += ["X%s_g%d %s %s %s VSS sg13cmos5l_%s" % (tag, i, n[i], n[i - 1], supply, cell) for i in range(1, stages)]
    if link:
        b[1] = "X%s_g1 %s %s %s %s %s VSS sg13cmos5l_o21ai_1" % (tag, n[1], link[0], link[1], n[0], supply)
    b += ["C%s_%d %s VSS %.4ff" % (tag, i, n[i], c_node + (extra if i == 1 else 0.0)) for i in range(stages)]
    return b, n[-1]


# ---------------------------------------------------------------- 1 power switch
def q_switch():
    loads = [1, 5, 10, 15]
    body = ["Vs CHIP 0 1.2"]
    for i in loads:
        body += ["Xsw%d T%d VSS CHIP CHIP %s" % (i, i, SWITCH), "I%d T%d 0 %dm" % (i, i, i)]
    ctl = ["op"] + ["let d%d = (v(CHIP)-v(T%d))*1e3" % (i, i) for i in loads]
    ctl += ["echo RES " + " ".join("$&d%d" % i for i in loads)]
    d = values("switch", spice("switch", "mos_tt", 27, body, ctl), len(loads))
    say("1 switch   voltage lost in the switch: " + ", ".join("%.1f mV at %d mA" % (x, i) for x, i in zip(d, loads)))
    say("           resistance about %.2f ohm" % (d[1] / loads[1]))
    return d[1] / loads[1]


# ---------------------------------------------------------------- 2 current
def solo(name, stages, cell, vdd, c_node, extra=0.0, tstop=25, corner="mos_tt", temp=27, link=None):
    """Frequency in GHz and average supply current in mA of one ring on an ideal supply."""
    b, out = ring("r", stages, cell, "VDD", "VDD", c_node, extra, link)
    ctl = ["save v(%s) i(vsup)" % out, "tran 5p %dn 0 2.5p" % tstop,
           "meas tran t1 when v(%s)=%.3f rise=5" % (out, vdd / 2),
           "meas tran t2 when v(%s)=%.3f rise=15" % (out, vdd / 2),
           "meas tran iav avg i(vsup) from=t1 to=t2",
           "let f = 10/(t2-t1)/1e9", "let ima = -iav*1e3", "echo RES $&f $&ima"]
    return values(name, spice(name, corner, temp, ["Vsup VDD 0 %.3f" % vdd] + b + [".ic v(%s)=0" % out], ctl), 2)


def q_current():
    f0, _ = solo("ring_c0", 11, "inv_2", 1.20, C_NODE)
    f1, _ = solo("ring_c1", 11, "inv_2", 1.20, C_NODE + 2)
    # choose the wiring capacitance that gives the frequency of the extracted layout
    c = C_NODE + 2 * (1 / LAYOUT_GHZ - 1 / f0) / (1 / f1 - 1 / f0)
    f, _ = solo("ring_cal", 11, "inv_2", 1.20, c)
    fr, i = solo("ring_crowd", 11, "inv_2", 1.20, c, link=("VDD", "VDD"))
    lo, _ = solo("ring_low", 11, "inv_2", 1.17, c)
    f5, _ = solo("ring5", 5, "inv_2", 1.20, c + C_FAST)
    lo5, _ = solo("ring5_low", 5, "inv_2", 1.17, c + C_FAST)
    fh, ih = solo("heavy", 5, "inv_8", 1.20, c)
    say("2 current  wiring set to %.1f fF per node, then INV-11 runs at %.3f GHz (layout simulation: %.3f)" % (c, f, LAYOUT_GHZ))
    say("           one crowd ring (with its link gate) runs at %.3f GHz and draws %.3f mA" % (fr, i))
    say("           one heavy ring runs at %.2f GHz and draws %.3f mA" % (fh, ih))
    say("           all 64 crowd rings %.1f mA, with the 8 heavy rings %.1f mA" % (64 * i, 64 * i + 8 * ih))
    s, s5 = (1 - lo / f) / 0.03, (1 - lo5 / f5) / 0.03
    say("           speed lost per volt: INV-11 %.2f / V, INV-5 %.2f / V" % (s, s5))
    return c, i, ih, f5, s5


# ---------------------------------------------------------------- 3 read-out at top speed
def q_readout(c, pool):
    cases = [("mos_ss", 1.08, 125), ("mos_ss", 1.20, -40), ("mos_tt", 1.20, 27), ("mos_ff", 1.20, 27), ("mos_ff", 1.32, -40)]

    def one(job):
        fast, (corner, vdd, temp) = job
        name = "read_%s_%s_%.2f_%d" % ("inv5" if fast else "inv8", corner, vdd, temp)
        body = ["Vsup VDD 0 %.3f" % vdd, "Vr RST 0 pwl(0 0 1n 0 1.02n %.3f)" % vdd]
        b, out = ring("r", 5 if fast else 11, "inv_2" if fast else "inv_8", "VDD", "VDD", c + C_FAST if fast else c)
        body += b
        if fast:                                    # INV-5 joins at the last gate of the read-out tree
            body += ["Xt5 osc VDD %s VDD VSS sg13cmos5l_nand2_2" % out]
        else:                                       # the inv_8 ring passes the whole tree
            body += ["Xt1 a %s VDD VDD VDD VDD VSS sg13cmos5l_nand4_1" % out,
                     "Xt2 b a VSS VSS VDD VSS sg13cmos5l_nor3_2", "Xt3 cc b VDD VDD VDD VSS sg13cmos5l_nand3_1",
                     "Xt4 d cc VSS VDD VSS sg13cmos5l_nor2_2", "Xt5 osc d VDD VDD VSS sg13cmos5l_nand2_2"]
            body += ["Cw%s %s VSS %.3ff" % (x, x, C_TREE) for x in ("a", "b", "cc", "d")]
        # first divider with the load of its three clock inputs and its own feedback
        body += ["Cwo osc VSS %.3ff" % C_TREE, "Xff q qn osc qn RST VDD VSS sg13cmos5l_dfrbp_1",
                 "Cwq q VSS %.3ff" % (9 + C_TREE), "Cwn qn VSS %.3ff" % C_NODE, ".ic v(%s)=0" % out]
        ctl = ["save v(%s) v(osc) v(q)" % out, "tran 5p 30n 0 2.5p"]
        for n, tag in ((out, "r"), ("osc", "o"), ("q", "q")):
            k = 2 if tag == "q" else 4
            ctl += ["meas tran %s1 when v(%s)=%.3f rise=%d" % (tag, n, vdd / 2, k),
                    "meas tran %s2 when v(%s)=%.3f rise=%d" % (tag, n, vdd / 2, k + (5 if tag == "q" else 10))]
            ctl += ["let d%s = (%s2-%s1)*1e9" % (tag, tag, tag), "echo EDGES %s $&d%s" % (tag, tag)]
        text = spice(name, corner, temp, body, ctl)
        # a signal that does not move has no edges to measure: that is a result, not a crash
        d = {k: float(v) for k, v in re.findall(r"^EDGES (\w) ([-+.\deE]+)\s*$", text, re.M)}
        if "r" not in d:
            sys.exit("%s did not finish. The simulator said:\n%s" % (name, text[-2500:]))
        return job, (10 / d["r"], d["r"] / d["o"] if d.get("o") else 0, d["r"] / d["q"] if d.get("q") else 0)

    say("3 readout  ring, corner, supply, temperature: frequency, and what the divider makes of it")
    good = True
    for (fast, k), (fr, ro, rq) in pool.map(one, [(f, k) for f in (True, False) for k in cases]):
        ok = abs(ro - 1) < 0.02 and abs(rq - 1) < 0.02
        good &= ok
        say("           %-5s %s %.2f V %4d C  %.3f GHz  %s" % ("INV-5" if fast else "inv_8", k[0], k[1], k[2], fr,
            "divides by 2" if ok else "FAILS (tree %.2f, divider %.2f of the right rate)" % (ro, rq)))
    return good


# ---------------------------------------------------------------- 4 the crowd
def crossings(t, v, level):
    return [t[i - 1] + (level - v[i - 1]) * (t[i] - t[i - 1]) / (v[i] - v[i - 1])
            for i in range(1, len(t)) if v[i - 1] < level <= v[i]]


def rate(x, a, b):
    """Mean frequency of the rising edges x (ns) between the times a and b."""
    x = [i for i in x if a <= i <= b]
    return (len(x) - 1) / (x[-1] - x[0])


def crowd_run(c, extra, linked, start, stop):
    """8 crowd rings and one sensor ring on the shared supply. Returns the times and the node voltages."""
    name = "linked" if linked else "crowd"
    body = ["Vs IDEAL 0 1.2", "Rpk IDEAL P1 2.4", "Lpk P1 CHIP 8n", "Cdie CHIP VSS 125p",
            "Xsw TILE VSS CHIP CHIP %s" % SWITCH_8, "Ctile TILE VSS 2.5p",
            "Ven EN 0 pwl(0 0 %.1fn 0 %.2fn 1.2)" % (start, start + 0.05), "Von ON 0 1.2",
            "Vlk LINK_N 0 %.1f" % (0 if linked else 1.2)]
    b, sensor = ring("s", 5, "inv_2", "TILE", "ON", c + C_FAST)
    body += b
    outs = []
    for i, e in enumerate(extra):
        b, o = ring("c%d" % i, 11, "inv_2", "TILE", "EN", c, e, ("c%d_0" % ((i + 7) % 8), "LINK_N"))
        body += b
        outs.append(o)
    nodes = ["tile", sensor] + outs
    data = "%s/%s.txt" % (WORK, name)
    ctl = ["save " + " ".join("v(%s)" % n for n in nodes), "tran 5p %.0fn 0 2.5p" % stop,
           "wrdata %s " % data + " ".join("v(%s)" % n for n in nodes), "echo RES 1"]
    body += [".ic v(%s)=0 v(TILE)=1.2 v(CHIP)=1.2" % sensor]
    values(name, spice(name, "mos_tt", 27, body, ctl), 1)
    cols = [[] for _ in range(1 + len(nodes))]
    for line in open(data):
        f = line.split()
        if len(f) == 2 * len(nodes):
            cols[0].append(float(f[0]) * 1e9)
            for k in range(len(nodes)):
                cols[k + 1].append(float(f[2 * k + 1]))
    return cols


def q_crowd(c, f5, s5, pool):
    start, stop, vth = 40.0, 200.0, 0.58
    # fF on one node of each ring: its wires, and random mismatch (1 SD = 0.53 % in speed)
    extra = [w + 2.0 - 11 * (c + 10.5) * 0.0053 * q for w, q in zip(WIRE, QUANTILES)]
    say("4 crowd    two long runs, this takes several minutes ...")
    cols, cols_link = pool.map(lambda x: crowd_run(c, extra, x, start, stop), (False, True))
    t, tile = cols[0], cols[1]

    def mean_v(a, b):
        s = [v for x, v in zip(t, tile) if a <= x < b]
        return sum(s) / len(s)

    before, after = mean_v(20, 39), mean_v(120, 200)
    say("           tile supply %.1f mV before, %.1f mV with the crowd: dip %.1f mV (lowest nanosecond %.1f mV)" % (
        1e3 * before, 1e3 * after, 1e3 * (before - after),
        1e3 * (before - min(mean_v(x, x + 1) for x in range(int(start), int(start) + 60)))))
    # the sensor ring as a voltmeter: every period gives one reading, compared with the true supply
    x = crossings(t, cols[2], vth)
    f_ref = rate(x, 20, 39)
    err, worst = 0.0, 0.0
    pts = [(a, b) for a, b in zip(x[::4], x[4::4]) if a > 20]
    for a, b in pts:
        seen = before - (1 - 4 / (b - a) / f_ref) / s5
        e = seen - mean_v(a, b)
        err += e * e
        worst = max(worst, abs(e))
    say("           sensor ring read as a voltmeter over 4 periods (%.1f ns): off by %.1f mV on average, %.1f mV at worst" % (
        4 / f_ref, 1e3 * (err / len(pts)) ** 0.5, 1e3 * worst))
    # locking: compare the speeds in the crowd with the speeds alone at the same voltage
    fc = [rate(crossings(t, cols[3 + i], vth), 120, 200) for i in range(8)]
    alone = list(pool.map(lambda i: solo("alone%d" % i, 11, "inv_2", after, c, extra[i], link=("VDD", "VDD"))[0], range(8)))
    mc, ma = sum(fc) / 8, sum(alone) / 8
    say("           ring      " + " ".join("%7d" % i for i in range(8)))
    say("           alone  %% " + " ".join("%+7.2f" % (100 * (f / ma - 1)) for f in alone))
    say("           crowd  %% " + " ".join("%+7.2f" % (100 * (f / mc - 1)) for f in fc))
    sa = (sum((f / ma - 1) ** 2 for f in alone) / 8) ** 0.5
    sc = (sum((f / mc - 1) ** 2 for f in fc) / 8) ** 0.5
    pairs = sum(abs(fc[i] - fc[i + 1]) / mc < 2e-4 for i in range(7))
    say("           spread %.2f %% alone, %.2f %% in the crowd, %d of 7 neighbours locked by the supply alone" % (100 * sa, 100 * sc, pairs))
    # the same rings with the link gates switched on
    t = cols_link[0]
    x = [crossings(t, cols_link[3 + i], vth) for i in range(8)]
    fl = [rate(e, 120, 200) for e in x]
    ml = sum(fl) / 8
    say("5 link     ring      " + " ".join("%7d" % i for i in range(8)))
    say("           linked %% " + " ".join("%+7.3f" % (100 * (f / ml - 1)) for f in fl))
    late = [min((b - a for b in x[i] if abs(b - a) < 0.5 / ml), key=abs, default=9) for i in range(8) for a in x[0][-20:-10]]
    say("           common speed %.4f GHz (unlinked average %.4f), spread %.4f %%, edges within %.0f ps of ring 0" % (
        ml, mc, 100 * (max(fl) - min(fl)) / ml, 1e3 * max(map(abs, late))))
    say("           the rings %s" % ("run in step" if (max(fl) - min(fl)) / ml < 2e-4 else "DO NOT RUN IN STEP"))


def main():
    t0 = time.time()
    with cf.ThreadPoolExecutor(max_workers=max(1, (os.cpu_count() or 2) // 2)) as pool:
        r = q_switch()
        c, i, ih, f5, s5 = q_current()
        say("           rough dip in the switch alone: %.0f mV for the crowd, %.0f mV with the heavy rings" % (64 * i * r, (64 * i + 8 * ih) * r))
        q_readout(c, pool)
        if "--quick" not in sys.argv:
            q_crowd(c, f5, s5, pool)
    say("done in %.0f min" % ((time.time() - t0) / 60))
    open("results_supply.txt", "w").write("\n".join(OUT) + "\n")
    print("wrote results_supply.txt")


if __name__ == "__main__":
    main()
