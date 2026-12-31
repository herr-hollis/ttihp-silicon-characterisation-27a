# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""Gate-level tests: the same chip as a netlist of library cells, after layout (make GATES=yes).

They prove that every ring survived synthesis and layout, still starts and stops, and that its pulses
reach the counter. The cell delays (gl_cells.v) are typical library values, so the speeds are only rough.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer, with_timeout
from cocotb.utils import get_sim_time

SEL, CROWD, LINE, WIN, GO = 0, 1, 2, 3, 4
ON, FREE, LINK, HEAVY, REFLEX, PATH = 0x80, 0x40, 0x20, 0x10, 0x80, 0x40
INV5, RC8, RC16, KS8, LINE_RING, KS16 = 64, 83, 85, 88, 89, 90


async def reset(dut, period=20):
    cocotb.start_soon(Clock(dut.clk, period, "ns").start())
    dut.ena.value, dut.ui_in.value, dut.uio_in.value, dut.rst_n.value = 1, 0, 0, 0
    await Timer(200, "ns")
    dut.rst_n.value = 1
    await Timer(100, "ns")


async def write(dut, addr, data):
    dut.ui_in.value = data
    for wr in (0, 1, 0):
        dut.uio_in.value = addr << 2 | wr << 5
        await Timer(20, "ns")


async def read(dut, addr):
    dut.uio_in.value = addr << 2
    await Timer(5, "ns")
    return int(dut.uo_out.value)


async def speed(dut):
    """Frequency of the selected ring in GHz, from the pin that carries it divided by 256."""
    await with_timeout(RisingEdge(dut.osc_div), 9, "us")
    t0 = get_sim_time("ns")
    await with_timeout(RisingEdge(dut.osc_div), 9, "us")
    return 256 / (get_sim_time("ns") - t0)


async def measure(dut):
    await write(dut, GO, 0)
    await Timer(200, "ns")
    assert not int(dut.done.value)
    await RisingEdge(dut.done)
    return await read(dut, 0) | await read(dut, 1) << 8 | await read(dut, 2) << 16


@cocotb.test()
async def test_gl_id(dut):
    await reset(dut)
    assert await read(dut, 3) == 0x53
    assert int(dut.uio_oe.value) == 0b11000011
    assert int(dut.uio_out.value) == 0


@cocotb.test()
async def test_gl_every_ring_runs(dut):
    """All 92 oscillators start in the finished netlist, and the empty slots stay silent."""
    await reset(dut)
    await write(dut, CROWD, FREE)
    f = {}
    for sel in range(92):
        await write(dut, SEL, ON | sel)
        await Timer(100, "ns")
        f[sel] = await speed(dut)
        assert 0.1 < f[sel] < 4, f"slot {sel}: {f[sel]:.3f} GHz"
        await write(dut, SEL, 0)
    dut._log.info("speed in GHz (library delays, no wires): " + ", ".join(f"{s}:{v:.2f}" for s, v in f.items() if s > 62))
    crowd = [f[s] for s in range(64)]
    assert max(crowd) / min(crowd) < 1.02, "the 64 crowd rings must be built from the same cells"
    assert f[64] > f[91] > f[65] > f[66], "fewer stages must be faster"
    assert f[RC8] / f[RC16] > 1.8 and f[KS8] / f[KS16] < 1.5, "ripple slows down with the width, Kogge-Stone hardly"
    for sel in (92, 95, 96, 127):
        await write(dut, SEL, ON | sel)
        await Timer(20, "ns")
        before = await read(dut, 0)
        await Timer(500, "ns")
        assert await read(dut, 0) == before, f"slot {sel} is empty but something runs"


@cocotb.test()
async def test_gl_count(dut):
    """A complete measurement with the real length of 65,536 clock cycles gives the same speed."""
    await reset(dut, period=5)
    for sel in (0, INV5):
        await write(dut, CROWD, FREE)
        await write(dut, SEL, ON | sel)
        await Timer(100, "ns")
        want = await speed(dut)
        await write(dut, CROWD, 0)
        n = await measure(dut)
        got = 2 * n / (65536 * 5)
        dut._log.info(f"slot {sel}: count {n}, {got:.4f} GHz, divider pin {want:.4f} GHz")
        assert abs(got / want - 1) < 0.005


@cocotb.test()
async def test_gl_delay_line(dut):
    """Every one of the six tap bits adds its share of delay."""
    await reset(dut)
    await write(dut, CROWD, FREE)
    period = {}
    for tap in (0, 1, 2, 4, 8, 16, 32, 63):
        await write(dut, SEL, 0)
        await write(dut, LINE, tap)
        await Timer(100, "ns")
        await write(dut, SEL, ON | LINE_RING)
        await Timer(100, "ns")
        await RisingEdge(dut.osc_div)
        t0 = get_sim_time("ns")
        await RisingEdge(dut.osc_div)
        period[tap] = (get_sim_time("ns") - t0) / 256
    step = (period[63] - period[0]) / 126
    dut._log.info(f"delay step {step:.3f} ns")
    assert 0.2 < step < 0.8
    for tap, p in period.items():
        assert abs(p - period[0] - 2 * tap * step) < step


@cocotb.test()
async def test_gl_path_and_reflex(dut):
    """Late edges are flagged, and the reflex rescues a path that is just too long."""
    await reset(dut)

    async def late(tap, flags=0):
        await write(dut, LINE, PATH | flags | tap)
        await write(dut, GO, 0)
        await Timer(700, "ns")
        seen = 0
        for _ in range(10):
            await Timer(40, "ns")
            seen += int(dut.late.value)
        return seen

    first = 35
    while not await late(first):
        first += 1
    # rising and falling edges are not equally fast, so between two taps only every second edge is late
    full = first
    while await late(full) < 10:
        full += 1
    dut._log.info(f"first late path: {first} steps, from {full} steps every edge is late")
    assert full - first <= 3
    assert await late(10) == 0 and await late(first, REFLEX) == 0
    assert await late(first + 8) == 10 and await late(first + 8, REFLEX) == 10


@cocotb.test()
async def test_gl_crowd(dut):
    """The sensor ring still counts with the whole crowd and the heavy load running."""
    await reset(dut)
    await write(dut, SEL, ON | INV5)
    await write(dut, CROWD, FREE)
    alone = await speed(dut)
    await write(dut, CROWD, FREE | HEAVY | 8)
    assert abs(await speed(dut) / alone - 1) < 0.01               # no supply model here
    await write(dut, CROWD, 0)
    await write(dut, SEL, 0)


@cocotb.test()
async def test_gl_link(dut):
    """The link gates: a linked crowd runs, all its rings at one speed, and a single ring ignores the link."""
    await reset(dut)
    await write(dut, CROWD, FREE)
    await write(dut, SEL, ON | 9)
    single = await speed(dut)
    await write(dut, CROWD, FREE | LINK)
    assert abs(await speed(dut) / single - 1) < 0.002
    await write(dut, SEL, 0)
    await write(dut, CROWD, FREE | LINK | 8)
    f = {}
    for ring in (0, 9, 31, 63):
        await write(dut, SEL, ON | ring)
        await Timer(300, "ns")
        f[ring] = await speed(dut)
    dut._log.info(f"alone {single:.4f} GHz, linked crowd {f}")
    assert max(f.values()) / min(f.values()) < 1.002 and abs(f[0] / single - 1) < 0.1
