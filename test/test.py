# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""Tests of the whole chip in RTL simulation.

Gate delays and the supply model are simple assumptions (src/cells.v and tb.v), so these tests check
the logic and the measurement method. They say nothing about the speed of the real chip.
"""

import os
import sys

import cocotb
from cocotb.clock import Clock
from cocotb.task import bridge, resume
from cocotb.triggers import ClockCycles, Timer

FULL = os.environ.get("FULL", "no") == "yes"
GATE = 65536 if FULL else 512          # clock cycles in one gate
T = 20.0                               # clock period in ns (50 MHz)

# ---- registers ----
SEL, CROWD, LINE, WIN, GO = 0, 1, 2, 3, 4
ON = 0x80
PULSE, FREE, LINK, HEAVY = 0x80, 0x40, 0x20, 0x10
REFLEX, PATH = 0x80, 0x40
WMODE = 0x80

# ---- slots ----
INV5, INV21, INV41, NAND2, NOR2, NAND3, AOI21, XOR2, BUF, FO3 = range(64, 74)
NAND4, NOR3, MUX2, XNOR2, A22OI, AND2, X1, X4, X8 = range(74, 83)
RC8, CS8, RC16, SKIP8, BK8, KS8, LINE_RING, KS16, REF = range(83, 92)

# Ring periods in ns that follow from the gate delays in src/cells.v
g = dict(inv=0.0265, oai=0.03, nand2=0.0265, nor2=0.0265, nand3=0.032, nand4=0.04, nor3=0.04, aoi=0.03, a22=0.04,
         xor=0.05, buf=0.045, mux=0.04, and2=0.04, x1=0.032, x4=0.0265, x8=0.0245, fa=0.06)
PERIOD = {INV5: 10 * g["inv"], INV21: 42 * g["inv"], INV41: 82 * g["inv"],
          NAND2: 22 * g["nand2"], NOR2: 22 * g["nor2"], NAND3: 22 * g["nand3"], AOI21: 22 * g["aoi"],
          XOR2: 2 * (g["nand2"] + 10 * g["xor"]), BUF: 2 * (g["nand2"] + 5 * g["buf"]), FO3: 22 * g["inv"],
          NAND4: 22 * g["nand4"], NOR3: 22 * g["nor3"], MUX2: 2 * (g["nand2"] + 5 * g["mux"]),
          XNOR2: 2 * (g["nand2"] + 10 * g["xor"]), A22OI: 22 * g["a22"], AND2: 2 * (g["nand2"] + 5 * g["and2"]),
          X1: 2 * (g["nand2"] + 10 * g["x1"]), X4: 2 * (g["nand2"] + 10 * g["x4"]),
          X8: 2 * (g["nand2"] + 10 * g["x8"]),
          RC8: 2 * (g["nand2"] + 8 * g["fa"]), RC16: 2 * (g["nand2"] + 16 * g["fa"]), REF: 22 * g["inv"]}
for ring in range(64):                 # in simulation every crowd ring has its own speed (see ring_link)
    PERIOD[ring] = 2 * (g["nand2"] + g["oai"] + 9 * g["inv"] * (992 + ring * 37 % 17) / 1000)


async def reset(dut, clock=True):
    if clock:
        cocotb.start_soon(Clock(dut.clk, T, "ns").start())
    dut.supply_on.value = 0
    dut.slow.value = 1.0
    dut.i_ring.value = 0.17e-3
    dut.dv_c.value = 0.0
    dut.i_l.value = 0.0
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await Timer(200, "ns")
    dut.rst_n.value = 1
    await Timer(100, "ns")


async def write(dut, addr, data):
    dut.ui_in.value = data
    dut.uio_in.value = addr << 2
    await Timer(30, "ns")
    dut.uio_in.value = (addr << 2) | 0x20
    await Timer(30, "ns")
    dut.uio_in.value = addr << 2
    await Timer(30, "ns")


async def read(dut, addr):
    dut.uio_in.value = addr << 2
    await Timer(5, "ns")
    return int(dut.uo_out.value)


async def measure(dut):
    """Start a measurement, wait for done (uio[0]) and return the 24-bit count."""
    await write(dut, GO, 0)
    await ClockCycles(dut.clk, 6)
    assert int(dut.uio_out.value) & 1 == 0, "done must drop when a measurement starts"
    for _ in range(4 * GATE):
        await ClockCycles(dut.clk, 8)
        if int(dut.uio_out.value) & 1:
            break
    else:
        raise AssertionError("done never went high")
    return await read(dut, 0) | (await read(dut, 1) << 8) | (await read(dut, 2) << 16)


def bank(dut):
    return dut.user_project.core.u_bank


async def small_crowd(dut):
    """Eight rings draw the current of 64. The supply dip is the same and the simulation is faster."""
    dut.i_ring.value = 8 * 0.17e-3
    dut.supply_on.value = 1


async def moving(dut, ns=60):
    """Which ring outputs change during a short time? Returns (crowd rings, other slots)."""
    b = bank(dut)
    c0, r0 = int(b.c.value), int(b.r.value)
    c, r = 0, 0
    for _ in range(int(ns / 0.137)):
        await Timer(137, "ps")
        c |= c0 ^ int(b.c.value)
        r |= r0 ^ int(b.r.value)
    return [i for i in range(64) if c >> i & 1], [64 + i for i in range(28) if r >> i & 1]


@cocotb.test()
async def test_id_and_reset_state(dut):
    """The ID can be read and nothing runs after reset."""
    await reset(dut)
    assert await read(dut, 3) == 0x53
    assert int(dut.uio_oe.value) == 0b11000011
    assert await moving(dut) == ([], [])
    assert await measure(dut) == 0


@cocotb.test()
async def test_every_ring_alone(dut):
    """Each slot starts exactly one oscillator, and the count gives its frequency."""
    await reset(dut)
    counts = {}
    for sel in range(92):
        await write(dut, SEL, ON | sel)
        await Timer(60, "ns")
        crowd, others = await moving(dut, 60)
        assert crowd + others == [sel], f"slot {sel}: these rings run: {crowd + others}"
        if sel in range(2, 62):
            continue                                             # one count per crowd ring would only cost time
        counts[sel] = await measure(dut)
        if sel in PERIOD:
            want = GATE * T / PERIOD[sel] / 2
            assert abs(counts[sel] - want) <= 2, f"slot {sel}: count {counts[sel]}, expected {want:.1f}"
    dut._log.info(f"counts: {counts}")
    f = {s: 2 * counts[s] / (GATE * T) for s in counts}          # GHz
    assert f[KS8] > f[RC8] > f[RC16], "Kogge-Stone should beat ripple in this model"
    assert f[CS8] > f[RC8] and f[SKIP8] > 0 and f[BK8] > f[RC8]
    assert f[RC8] / f[RC16] > 1.8 and f[KS8] / f[KS16] < 1.4, "ripple slows down with the width, Kogge-Stone hardly"
    dut._log.info("frequency in GHz (model): " + ", ".join(f"{s}:{v:.3f}" for s, v in f.items() if s >= 64))


@cocotb.test()
async def test_empty_slots_are_quiet(dut):
    await reset(dut)
    for sel in [92, 95, 96, 100, 127]:
        await write(dut, SEL, ON | sel)
        await Timer(20, "ns")
        assert await moving(dut, 20) == ([], [])
        assert await measure(dut) == 0
    await write(dut, SEL, 5)                                     # a ring is chosen but on = 0
    assert await moving(dut, 20) == ([], [])


@cocotb.test()
async def test_crowd_size(dut):
    """level switches 8 rings at a time, and the heavy load only runs with its own bit."""
    await reset(dut)
    await write(dut, SEL, ON | XOR2)
    for level in range(9):
        await write(dut, CROWD, level)
        await Timer(20, "ns")
        crowd, others = await moving(dut, 20)
        assert crowd == list(range(8 * level)) and others == [XOR2]
    h = [bank(dut).g_heavy[i].u.n for i in range(8)]

    async def heavy_moves():
        seen = [set() for _ in h]
        for _ in range(60):
            await Timer(37, "ps")
            for s, n in zip(seen, h):
                s.add(int(n.value))
        return [len(s) > 1 for s in seen]

    assert not any(await heavy_moves())
    await write(dut, CROWD, HEAVY)
    assert all(await heavy_moves())
    assert (await moving(dut, 20))[0] == []


@cocotb.test()
async def test_crowd_slows_the_ring(dut):
    """With the supply model on, the count follows the supply dip that the crowd causes."""
    await reset(dut)
    await write(dut, SEL, ON | XOR2)
    alone = await measure(dut)
    await small_crowd(dut)
    for setting in (1, HEAVY, HEAVY | 1):
        await write(dut, CROWD, setting)
        await Timer(3000, "ns")                                  # let the ringing die out
        n = await measure(dut)
        want = alone / dut.slow.value
        dut._log.info(f"crowd {setting:#04x}: supply {1e3 * dut.dv.value:.1f} mV, count {alone} -> {n}")
        assert abs(n - want) <= 2, (n, want)


@cocotb.test()
async def test_scope_window(dut):
    """Scope mode counts only in clock cycle k of every 32. Its reading must equal the average speed
    of the ring inside that window, before, during and after the start of the crowd."""
    await reset(dut)
    await write(dut, SEL, ON | 0)
    await small_crowd(dut)
    await write(dut, CROWD, PULSE | HEAVY | 1)
    f0 = 1 / PERIOD[0]
    repeats = GATE // 32
    worst = 0
    for k, tap in [(15, 0), (16, 0), (17, 0), (31, 0), (0, 0), (16, 20), (17, 20)]:
        await write(dut, WIN, WMODE | k)
        await write(dut, LINE, tap)
        dut.true_sum.value, dut.true_n.value = 0.0, 0
        n = await measure(dut)
        speed = n / (repeats * T * f0 / 2)
        true = dut.true_sum.value / int(dut.true_n.value)
        assert abs(int(dut.true_n.value) * 0.05 - repeats * T) <= 1, "window must be open for one clock cycle per 32"
        worst = max(worst, abs(speed - true))
        dut._log.info(f"k {k:2d} tap {tap:2d}: speed read {speed:.4f}, true {true:.4f}")
    limit = 0.0015 if FULL else 0.03                             # counting noise of 2,048 or 16 windows
    assert worst < limit, worst


@cocotb.test()
async def test_delay_line_steps(dut):
    """The line runs as a ring, so its own step can be measured. The tap must be set while the line is
    switched off: a change on the run can leave several edges in the loop."""
    await reset(dut)
    period = {}
    for tap in (0, 1, 2, 4, 8, 16, 31, 32, 63):
        await write(dut, SEL, 0)
        await write(dut, LINE, tap)
        await Timer(100, "ns")
        await write(dut, SEL, ON | LINE_RING)
        n = await measure(dut)
        period[tap] = GATE * T / 2 / n
    dut._log.info("line period in ns: " + ", ".join(f"{k}:{v:.2f}" for k, v in period.items()))
    # loop: NAND2, 8 multiplexers and tap delay cells, passed twice per period
    for tap, p in period.items():
        want = 2 * (0.0265 + 8 * 0.04 + 0.4 * tap)
        assert abs(p - want) < 0.02 * want, (tap, p, want)


@cocotb.test()
async def test_path_and_reflex(dut):
    """An edge that needs more than one clock period is a miss. The crowd makes the path slower, so
    a path that just works alone misses with the crowd on. The reflex rescues it."""
    await reset(dut)
    await write(dut, SEL, ON | 0)
    every = GATE * T / PERIOD[0] / 2                             # count when every test is a miss

    async def missed(tap, flags=0):
        await write(dut, LINE, PATH | flags | tap)
        return await measure(dut) * dut.slow.value / every

    # launch multiplexer, 6 block multiplexers and tap delay cells against 20 ns
    assert await missed(20) == 0
    assert await missed(48) == 0
    assert await missed(49) == 0                                 # 0.28 + 49 x 0.4 = 19.88 ns
    assert abs(await missed(50) - 1) < 0.01                      # 20.28 ns
    assert abs(await missed(63) - 1) < 0.01
    await small_crowd(dut)
    await write(dut, CROWD, 1)
    await Timer(3000, "ns")
    late, saved = await missed(49), await missed(49, REFLEX)
    dut._log.info(f"tap 49, crowd on ({1e3 * dut.dv.value:.1f} mV): missed {late:.3f}, with reflex {saved:.3f}")
    assert abs(late - 1) < 0.01 and saved == 0
    assert await missed(20, REFLEX) == 0
    assert abs(await missed(63, REFLEX) - 1) < 0.01              # the reflex cannot save a hopeless path


@cocotb.test()
async def test_capture_clock_is_clean(dut):
    """While the reflex switches on and off, the capture clock gives exactly one edge per test."""
    await reset(dut)
    await write(dut, SEL, ON | 0)
    await small_crowd(dut)
    await write(dut, CROWD, PULSE | HEAVY | 1)
    await write(dut, LINE, REFLEX | PATH | 48)
    p = dut.user_project.core.u_path
    await write(dut, GO, 0)
    await Timer(1500, "ns")
    edges, launches, lates, widths = 0, 0, set(), []
    c_old, l_old, t_rise = int(p.cap_clk.value), int(p.c2.value), None
    for i in range(int(12000 / 0.05)):
        await Timer(50, "ps")
        c, l = int(p.cap_clk.value), int(p.c2.value)
        lates.add(int(p.late.value))
        if c and not c_old:
            edges += 1
            t_rise = i
        if c_old and not c and t_rise is not None:
            widths.append((i - t_rise) * 0.05)
        launches += l and not l_old
        c_old, l_old = c, l
    dut._log.info(f"{launches} launches, {edges} capture edges, shortest high pulse {min(widths):.2f} ns, late seen {lates}")
    assert lates == {0, 1}, "this test needs the reflex to switch"
    assert abs(edges - launches) <= 1
    assert min(widths) > T / 2


@cocotb.test()
async def test_link_pulls_rings_into_step(dut):
    """Eight crowd rings with different speeds run at one single speed when they are linked (four are read)."""
    await reset(dut)

    async def counts(flags):
        await write(dut, SEL, 0)
        await write(dut, CROWD, flags)                           # set the link while the rings are at rest
        await write(dut, CROWD, flags | 1)                       # then start rings 0 to 7
        out = []
        for ring in (0, 3, 5, 7):
            await write(dut, SEL, ON | ring)
            out.append(await measure(dut))
        return out

    apart, linked = await counts(0), await counts(LINK)
    dut._log.info(f"counts without link {apart}, with link {linked}")
    assert len(set(apart)) == 4 and max(apart) - min(apart) > 0.01 * min(apart)
    assert max(linked) - min(linked) <= 1
    assert min(apart) - 1 <= linked[0] <= max(apart) + 1
    # With the link on, a ring whose neighbour is off still runs at its own speed. Ring 6 is off too, but its
    # link gate listens to ring 5, so its gates move along. Only the selected ring 5 is counted.
    await write(dut, CROWD, LINK)
    await write(dut, SEL, ON | 5)
    assert (await moving(dut, 20)) == ([5, 6], [])
    assert abs(await measure(dut) - GATE * T / PERIOD[5] / 2) <= 2


@cocotb.test()
async def test_free_mode(dut):
    """In free mode the counter never stops: uio[1] is the ring divided by 256, uio[7] the audio tone."""
    await reset(dut)
    await write(dut, SEL, ON | 0)
    await write(dut, CROWD, FREE)
    await Timer(200, "ns")

    async def period(bit):
        def level():
            return int(dut.uio_out.value) >> bit & 1
        async def rise():
            while level():
                await Timer(1, "ns")
            while not level():
                await Timer(1, "ns")
            return cocotb.utils.get_sim_time("ns")
        a = await rise()
        return await rise() - a

    assert abs(await period(1) - 256 * PERIOD[0]) <= 1.5
    # the audio output is counter bit 19; it is far too slow to simulate, so check the wiring
    core = dut.user_project.core
    assert (int(dut.uio_out.value) >> 7 & 1) == (int(core.cnt.value) >> 19 & 1)
    # a crowd can be added while the tone plays
    await write(dut, CROWD, FREE | 1)
    assert (await moving(dut, 10))[0] == list(range(8))
    # and measurements work again afterwards
    await write(dut, CROWD, 0)
    assert abs(await measure(dut) - GATE * T / PERIOD[0] / 2) <= 2


@cocotb.test()
async def test_restart_and_reset(dut):
    """A second start during a measurement begins a new one; reset stops everything."""
    await reset(dut)
    await write(dut, SEL, ON | 0)
    await write(dut, GO, 0)
    await ClockCycles(dut.clk, 200)
    assert abs(await measure(dut) - GATE * T / PERIOD[0] / 2) <= 2
    await write(dut, CROWD, 1)
    await write(dut, GO, 0)
    await ClockCycles(dut.clk, 100)
    dut.rst_n.value = 0
    await Timer(20, "ns")
    assert await moving(dut, 20) == ([], [])
    assert int(dut.uio_out.value) & 1 == 0
    dut.rst_n.value = 1
    await Timer(40, "ns")
    assert await moving(dut, 20) == ([], [])


@cocotb.test()
async def test_board_script(dut):
    """The script for the real demo board (board/oscilloscope.py) drives the simulated chip."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "board"))
    import oscilloscope as s
    s.GATE = GATE
    await reset(dut)

    class SimPort:
        @resume
        async def set(self, addr, data, wr):
            dut.ui_in.value = data
            dut.uio_in.value = addr << 2 | wr << 5
            await Timer(30, "ns")

        @resume
        async def get(self):
            await Timer(5, "ns")
            return int(dut.uo_out.value)

        @resume
        async def done(self):
            await Timer(400, "ns")
            return int(dut.uio_out.value) & 1

        def clock(self, hz):
            return 1e9 / T

    @bridge
    def script():
        c = s.connect(SimPort())
        f = {slot: c.freq(slot) for slot in (0, 5, INV5, NAND2, KS8)}
        step, fixed = c.step_ns()
        shares = s.breaking_point(c, show=False, taps=(40, 49, 50, 52, 53, 60), levels=(0,))
        steps = s.in_step(c, rings=8, show=False)
        c.quiet()
        return f, step, fixed, shares, steps

    f, step, fixed, shares, (apart, linked) = await script()
    dut._log.info(f"board script: {f}, step {step:.4f} ns, fixed part {fixed:.3f} ns, late {shares}")
    for slot in (0, 5, INV5, NAND2):
        assert abs(f[slot] * PERIOD[slot] - 1) < 1e-3
    assert abs(step - 0.4) < 0.005 and abs(fixed - (0.0265 + 8 * 0.04)) < 0.02
    alone, rescued = shares[0][0], shares[1][0]
    assert [round(x, 2) for x in alone] == [0, 0, 1, 1, 1, 1]      # 20 ns are 49 steps
    assert [round(x, 2) for x in rescued] == [0, 0, 0, 0, 1, 1]    # the reflex buys three steps
    dut._log.info(f"eight rings apart {apart}, linked {linked}")
    assert len(set(apart)) == 8 and max(linked) - min(linked) <= 2.1 / (GATE * T)
    assert await moving(dut, 20) == ([], [])
