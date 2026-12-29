# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""A pretend chip for rehearsing the demo before the real one arrives.

It answers the same register commands as the chip. EVERYTHING IT REPORTS IS MADE UP FROM A MODEL:
 - ten ring speeds come from layout-extracted ngspice simulations (typical, 1.20 V, 27 C) of the
   previous version of the chip;
   the other speeds are the library delays of the placed netlist, without wires
 - the supply numbers (2.5 ohm switch and wiring, 1 nH, 0.3 ohm, 1 nF, 0.17 mA per ring, 0.43 mA per
   heavy ring) are estimates or assumptions, not values of the Tiny Tapeout chip
 - the wires make the crowd rings differ by 2 % (estimated from an earlier layout), random mismatch adds
   0.53 % (simulated)

    python3 virtual_chip.py [chip number]
"""
import math
import random

import oscilloscope as s

# GHz. First ten: extracted layout, simulation. Others: typical library delays, simulation.
SPEED = {91: 1.265, 0: 0.988, 90: 0.683, 64: 2.435, 65: 0.732, 67: 0.940, 68: 0.759, 69: 0.554, 70: 0.577, 71: 0.419, 72: 1.153, 73: 0.631,
         66: 0.310, 74: 0.535, 75: 0.474, 76: 0.808, 77: 0.470, 78: 0.511, 79: 1.066, 80: 1.078, 81: 1.152, 82: 1.155,
         83: 0.404, 84: 0.659, 85: 0.208, 86: 0.708, 87: 0.822, 88: 0.822}
R_SW, L_PK, R_PK, C_DIE = 2.5, 1.0e-9, 0.3, 1.0e-9
I_RING, I_HEAVY = 0.17e-3, 0.43e-3
STEP, LINE0, JITTER = 0.40, 0.95, 0.03          # ns: delay step, fixed part of the line, noise of an arrival


class VirtualPort:
    def __init__(self, chip=1):
        r = random.Random(chip)
        self.noise = random.Random(chip + 1000)
        self.corner = 1 + 0.04 * r.gauss(0, 1)                  # this chip is a bit faster or slower
        self.random = [1 + 0.0053 * r.gauss(0, 1) for _ in range(128)]     # transistors: different on every chip
        w = random.Random(0)                                                # wires: the same on every chip
        self.wires = [1 + 0.02 * w.gauss(0, 1) if i < 64 else 1 for i in range(128)]
        self.reg, self.last, self.n, self.hz = [0] * 4, 0, 0, 50000000

    # ---- pins ----
    def set(self, addr, data, wr):
        if wr and not self.last:
            if addr < 4:
                self.reg[addr] = data
            else:
                self.n = self.measure()
        self.last, self.addr = wr, addr

    def get(self):
        return 0x53 if self.addr & 3 == 3 else self.n >> 8 * (self.addr & 3) & 0xFF

    def done(self):
        return 1

    def clock(self, hz):
        self.hz = hz
        return hz

    # ---- physics ----
    def current(self):
        r1 = self.reg[1]
        return 8 * min(r1 & 15, 8) * I_RING + (8 * I_HEAVY if r1 & 16 else 0)

    def sag(self, t):
        """Supply change in V, t ns after the crowd starts (one start, from rest)."""
        if t <= 0:
            return 0.0
        a = R_PK / (2 * L_PK)
        w = math.sqrt(1 / (L_PK * C_DIE) - a * a)
        x = t * 1e-9
        e = math.exp(-a * x)
        # voltage of the die capacitance when a constant current starts to flow out of it
        ring = R_PK * (1 - e * (math.cos(w * x) + a / w * math.sin(w * x))) + e * math.sin(w * x) / (w * C_DIE)
        return -self.current() * (R_SW + ring)

    def supply(self, t, period):
        """Supply change in V during the repeating pattern: crowd off for 16 clock cycles, on for 16."""
        v = 0.0
        for n in range(-2, 1):
            v += self.sag(t - 32 * n * period) - self.sag(t - (32 * n + 16) * period)
        return v

    def base(self, slot):
        return SPEED.get(0 if slot < 64 else slot, 0) * self.corner * self.random[slot] * self.wires[slot]

    def measure(self):
        r0, r1, r2, r3 = self.reg
        slot, tap, period = r0 & 127, r2 & 63, 1e9 / self.hz
        if not r0 & 128 or (slot not in SPEED and slot > 63 and slot != s.LINE):
            return 0
        gate, pulse, path, reflex = s.GATE * period, r1 & 128, r2 & 64, r2 & 128
        static = 0.0 if pulse else -self.current() * (R_SW + R_PK)
        slow = 1 + s.SENS * static
        if slot == s.LINE:
            return int(gate / (2 * (LINE0 + STEP * tap) / self.corner / slow) / 2)
        f = self.base(slot)
        if slot < 64 and r1 & 32 and r1 & 15:                              # linked crowd: one common speed
            n = 8 * min(r1 & 15, 8)
            if slot < n:
                f = sum(self.base(i) for i in range(n)) / n
        start = 0.0 if path else (LINE0 + STEP * tap) / self.corner      # when the crowd really starts
        if r3 & 128:                                                      # scope: one clock cycle in 32
            k, m, sub = r3 & 31, s.GATE // 32, 40
            mean = 0.0
            for i in range(sub):
                t = (k - 16) * period + (i + 0.5) * period / sub - start
                mean += 1 + s.SENS * (self.supply(t, period) if pulse else static)
            edges = f * mean / sub * period / 2
            part = edges - int(edges)
            n = m * edges + self.noise.gauss(0, math.sqrt(m * part * (1 - part)))
        else:
            n = f * slow * gate / 2 + self.noise.uniform(-0.5, 0.5)
        if path:
            late = (LINE0 + STEP * tap) / self.corner / slow
            limit = period
            early = 0.5 * (1 + math.erf((late + STEP - limit) / JITTER / 1.414))   # the warning path is one step longer
            if reflex and early > 0.5:
                limit += 3 * STEP / self.corner / slow
            n *= 0.5 * (1 + math.erf((late - limit) / JITTER / 1.414))
        return max(0, int(n + 0.5))


if __name__ == "__main__":
    import sys
    chip = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    print("PRETEND CHIP number %d: every number below comes from a model, not from silicon\n" % chip)
    c = s.connect(VirtualPort(chip))
    s.gates(c)
    print("\nSupply droop when 64 crowd rings and 8 heavy rings start")
    s.droop(c)
    print("\nPath length (28 to 63 steps) against crowd size")
    s.breaking_point(c)
    print("64 crowd rings, first apart, then linked")
    s.in_step(c)
    print("\nID card of this chip and of a second one")
    a, b = s.id_card(c), s.id_card(s.connect(VirtualPort(chip + 1)))
    print("random differences between transistors: %.2f %% per ring" % s.compare(a, b))
