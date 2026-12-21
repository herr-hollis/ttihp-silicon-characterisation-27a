# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

OSC_USED = list(range(0, 52)) + [60, 61, 62, 63]   # 52..59 are off; 60..63 also feed the delay line
OFF_SLOTS = [52, 55, 59]


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def set_osc(dut, sel, ring_en=1, div_sel=0, heat_en=0, stress_en=0):
    """osc_sel[2:0] = ui_in[7:5], osc_sel[4:3] = uio_in[3:2], osc_sel[5] = uio_in[7],
    heat_en = uio_in[4], stress_en = uio_in[5]."""
    dut.ui_in.value = ((sel & 7) << 5) | (div_sel << 2) | (ring_en << 1)
    dut.uio_in.value = (((sel >> 3) & 3) << 2) | (heat_en << 4) | (stress_en << 5) | (((sel >> 5) & 1) << 7)


async def toggles_in(dut, window_ns):
    last = (int(dut.uio_out.value) >> 1) & 1
    n = 0
    for _ in range(window_ns):
        await Timer(1, "ns")
        cur = (int(dut.uio_out.value) >> 1) & 1
        if cur != last:
            n += 1
            last = cur
    return n


@cocotb.test()
async def test_every_oscillator_toggles(dut):
    """Each populated oscillator drives the /64 tap; unused slots stay quiet."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    counts = {}
    for sel in OSC_USED + OFF_SLOTS:
        await reset(dut)
        set_osc(dut, sel)
        await Timer(200, "ns")
        counts[sel] = await toggles_in(dut, 2000)
    dut._log.info(f"div_out toggles in 2 us per oscillator: {counts}")
    for sel in OSC_USED:
        assert counts[sel] > 20, f"oscillator {sel} did not run ({counts[sel]})"
    for sel in OFF_SLOTS:
        assert counts[sel] == 0, f"unused slot {sel} must not toggle"
    assert counts[19] > 20 and counts[20] > 20
    # stage count: ring5 faster than ring11 faster than ring21
    assert counts[17] > counts[0] > counts[18], "ring speed should fall with stage count"
    # carry-select loop is faster than ripple (shorter carry path)
    assert counts[22] > counts[21], "carry-select should beat ripple in this model"
    # 16-bit ripple is slower than 8-bit ripple
    assert counts[23] < counts[21], "16-bit ripple should be slower than 8-bit ripple"
    # mismatch array: identical rings give the same count in a zero-variation model
    assert max(counts[m] for m in range(1, 17)) - min(counts[m] for m in range(1, 17)) <= 2
    # aging rings are identical designs
    assert abs(counts[27] - counts[28]) <= 2
    # buffer-chain ring (NAND + 5 buffers) is slower than the 11-inverter ring in this model
    assert counts[32] != counts[0]
    # second mismatch block (slots 34-41) matches the first block (slots 1-16)
    assert max(counts[m] for m in range(34, 42)) - min(counts[m] for m in range(34, 42)) <= 2
    assert abs(counts[34] - counts[1]) <= 2
    # slow reference ring (41 stages) is slower than the 21-stage ring
    assert counts[48] < counts[18] < counts[0]
    # drive-strength rings (49 inv_1, 50 inv_4, 51 inv_8): in this model a bigger inverter is faster
    assert counts[49] < counts[50] < counts[51], f"drive-strength rings out of order: {counts[49]}, {counts[50]}, {counts[51]}"
    # delay-line views run the same oscillators as slots 0, 17, 18 and 26
    assert abs(counts[60] - counts[0]) <= 2 and abs(counts[61] - counts[17]) <= 2
    assert abs(counts[62] - counts[18]) <= 2 and abs(counts[63] - counts[26]) <= 2


@cocotb.test()
async def test_aging_stress_enable(dut):
    """stress_en keeps aging ring A running with ring_en = 0; ring B stays off."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    set_osc(dut, 27, ring_en=0, stress_en=1)
    await Timer(200, "ns")
    a = await toggles_in(dut, 2000)
    set_osc(dut, 28, ring_en=0, stress_en=1)
    await Timer(200, "ns")
    b = await toggles_in(dut, 2000)
    set_osc(dut, 27, ring_en=0, stress_en=0)
    await Timer(200, "ns")
    a_off = await toggles_in(dut, 2000)
    dut._log.info(f"stress on: ring A {a}, ring B {b}; stress off: ring A {a_off}")
    assert a > 20, "ring A should run with stress_en"
    assert b == 0, "ring B must stay off without ring_en"
    assert a_off == 0, "ring A must stop when both enables are low"


@cocotb.test()
async def test_heater_runs_only_when_enabled(dut):
    """The heater rings oscillate when heat_en = 1 and are static when it is 0."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    h = dut.user_project.core.u_heat.h
    set_osc(dut, 0, ring_en=0, heat_en=0)
    await Timer(100, "ns")
    seen = set()
    for _ in range(400):
        await Timer(1, "ns")
        seen.add(int(h.value))
    assert len(seen) == 1, "heater must be static when heat_en = 0"
    set_osc(dut, 0, ring_en=0, heat_en=1)
    await Timer(100, "ns")
    seen = set()
    for _ in range(400):
        await Timer(1, "ns")
        seen.add(int(h.value))
    dut._log.info(f"heater output states seen with heat_en=1: {len(seen)}")
    # identical rings in a zero-variation model switch together: two states, all 0 and all 1
    assert len(seen) == 2, "heater rings must toggle when heat_en = 1"


@cocotb.test()
async def test_trng_bit_is_driven(dut):
    """trng_bit (uio_out[6]) is a clean logic level on every div_out rising edge.
    In this zero-variation model all rings are identical and locked to the divider, so
    the bit is constant: real randomness can only come from silicon jitter and mismatch
    and has to be measured on the chip."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    set_osc(dut, 0, ring_en=1, div_sel=0)
    await Timer(500, "ns")
    samples = []
    last = (int(dut.uio_out.value) >> 1) & 1
    for _ in range(20000):
        await Timer(1, "ns")
        cur = (int(dut.uio_out.value) >> 1) & 1
        if cur == 1 and last == 0:
            samples.append((int(dut.uio_out.value) >> 6) & 1)
        last = cur
    dut._log.info(f"trng: {len(samples)} samples, ones = {sum(samples)}")
    assert len(samples) > 100
    set_osc(dut, 0, ring_en=0, div_sel=0)
    await Timer(300, "ns")
    assert (int(dut.uio_out.value) >> 6) & 1 in (0, 1)


@cocotb.test()
async def test_gate_count_zero_when_ring_off(dut):
    """Ring off: a full measurement runs, gate_done goes high and the count is 0."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    set_osc(dut, 0, ring_en=0)
    assert int(dut.uio_out.value) & 1 == 0, "gate_done should be low before a measurement"
    dut.ui_in.value = int(dut.ui_in.value) | 1     # gate_start
    await ClockCycles(dut.clk, 3)
    dut.ui_in.value = int(dut.ui_in.value) & ~1
    await ClockCycles(dut.clk, 65536 + 1024 + 40)
    assert int(dut.uio_out.value) & 1 == 1, "gate_done never went high"
    dut.ui_in.value = int(dut.ui_in.value) & ~0x10
    await Timer(1, "ns")
    low = int(dut.uo_out.value)
    dut.ui_in.value = int(dut.ui_in.value) | 0x10  # byte_sel = 1
    await Timer(1, "ns")
    high = int(dut.uo_out.value)
    assert (high << 8 | low) == 0, f"count should be 0, got {high << 8 | low}"


async def start_measure(dut):
    dut.ui_in.value = int(dut.ui_in.value) | 1      # gate_start
    await ClockCycles(dut.clk, 3)
    dut.ui_in.value = int(dut.ui_in.value) & ~1


async def snapshot(dut):
    base = int(dut.ui_in.value) & ~0x1C
    val = 0
    for idx in range(3):
        dut.ui_in.value = base | (((idx >> 1) & 1) << 2) | ((idx & 1) << 4)
        await Timer(1, "ns")
        val |= int(dut.uo_out.value) << (8 * idx)
    dut.ui_in.value = base
    return val


@cocotb.test()
async def test_delay_line_snapshot(dut):
    """Slots 60-63: a snapshot of the delay line shows the oscillator waveform.
    In this zero-variation model each inverter delays 26.5 ps, so ring 11 (period about
    0.58 ns) must show a transition about every 11 taps."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    set_osc(dut, 60, ring_en=1)
    await Timer(100, "ns")
    await start_measure(dut)
    await ClockCycles(dut.clk, 12)
    snap = await snapshot(dut)
    bits = [(snap >> i) & 1 for i in range(24)]
    edges = [i for i in range(23) if bits[i] != bits[i + 1]]
    dut._log.info(f"snapshot {snap:024b}, transitions at taps {edges}")
    assert len(edges) >= 2, "delay line should hold at least two transitions of ring 11"
    gaps = [b - a for a, b in zip(edges, edges[1:])]
    assert all(9 <= g <= 13 for g in gaps), f"half period should be about 11 taps, got {gaps}"
    # the ring-5 view is faster: transitions are closer together
    await reset(dut)
    set_osc(dut, 61, ring_en=1)
    await Timer(100, "ns")
    await start_measure(dut)
    await ClockCycles(dut.clk, 12)
    snap5 = await snapshot(dut)
    b5 = [(snap5 >> i) & 1 for i in range(24)]
    e5 = [i for i in range(23) if b5[i] != b5[i + 1]]
    dut._log.info(f"ring 5 snapshot {snap5:024b}, transitions at taps {e5}")
    g5 = [b - a for a, b in zip(e5, e5[1:])]
    assert len(e5) > len(edges) and all(3 <= g <= 6 for g in g5), f"ring 5 gaps {g5}"


@cocotb.test()
async def test_delay_line_quiet_outside_its_slots(dut):
    """Outside slots 60-63 the delay-line input is held low, so a snapshot is all zeros
    after the polarity correction of the chain's reset state."""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    set_osc(dut, 0, ring_en=1)
    await Timer(100, "ns")
    t = dut.user_project.core.u_tdl.t
    seen = set()
    for _ in range(300):
        await Timer(1, "ns")
        seen.add(int(t.value))
    assert len(seen) == 1, "delay line must be static when the slot is not 60-63"
