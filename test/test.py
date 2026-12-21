# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

OSC_USED = list(range(0, 23))      # 0..22 are populated, 23..31 are off


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def set_osc(dut, sel, ring_en=1, div_sel=0):
    """osc_sel[2:0] = ui_in[7:5], osc_sel[4:3] = uio_in[3:2]."""
    dut.ui_in.value = ((sel & 7) << 5) | (div_sel << 2) | (ring_en << 1)
    dut.uio_in.value = ((sel >> 3) & 3) << 2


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
    for sel in OSC_USED + [23, 31]:
        await reset(dut)
        set_osc(dut, sel)
        await Timer(200, "ns")
        counts[sel] = await toggles_in(dut, 2000)
    dut._log.info(f"div_out toggles in 2 us per oscillator: {counts}")
    for sel in OSC_USED:
        assert counts[sel] > 20, f"oscillator {sel} did not run ({counts[sel]})"
    assert counts[23] == 0 and counts[31] == 0, "unused slots must not toggle"
    assert counts[19] > 20 and counts[20] > 20
    # stage count: ring5 faster than ring11 faster than ring21
    assert counts[17] > counts[0] > counts[18], "ring speed should fall with stage count"
    # carry-select loop is faster than ripple (shorter carry path)
    assert counts[22] > counts[21], "carry-select should beat ripple in this model"
    # mismatch array: identical rings give the same count in a zero-variation model
    assert max(counts[m] for m in range(1, 17)) - min(counts[m] for m in range(1, 17)) <= 2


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
