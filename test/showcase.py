# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""The demo as one short simulation for the wave viewer:

    make SHOW=yes
    gtkwave tb.vcd showcase.gtkw

The supply values and gate delays are assumptions (see tb.v), so say "simulation" when you show it.
"""

import cocotb
from cocotb.triggers import Timer

from test import CROWD, GO, HEAVY, INV5, LINE, LINK, ON, PATH, PULSE, REFLEX, SEL, reset, write


@cocotb.test()
async def showcase(dut):
    def label(text):
        dut.act.value = int.from_bytes(text.encode(), "big")

    await reset(dut)
    await write(dut, SEL, ON | INV5)
    dut.supply_on.value = 1

    # 1. the crowd starts and stops, and the supply droops each time
    label("DROOP")
    await write(dut, CROWD, PULSE)
    await write(dut, CROWD, PULSE | HEAVY | 8)
    await write(dut, GO, 0)
    await Timer(1500, "ns")

    # 2. a path of 49 delay steps is just fast enough ...
    label("IN TIME")
    await write(dut, CROWD, 0)
    await write(dut, LINE, PATH | 49)
    await write(dut, GO, 0)
    await Timer(700, "ns")
    # ... until the crowd runs and the supply droops
    label("LATE")
    await write(dut, CROWD, 8)
    await Timer(900, "ns")
    # 3. the rescue gives the signal more time
    label("RESCUED")
    await write(dut, LINE, REFLEX | PATH | 49)
    await Timer(900, "ns")

    # 4. rings that start together drift apart, because each has its own speed ...
    label("APART")
    await write(dut, CROWD, 0)
    await write(dut, LINE, 0)
    await Timer(100, "ns")
    await write(dut, CROWD, 1)
    await Timer(500, "ns")
    # ... and stay in step when they are linked
    label("IN STEP")
    await write(dut, CROWD, 0)
    await Timer(50, "ns")
    await write(dut, CROWD, LINK)
    await write(dut, CROWD, LINK | 1)
    await Timer(500, "ns")

    label("END")
    await write(dut, CROWD, 0)
    dut._log.info("now open it:  gtkwave tb.vcd showcase.gtkw")
