# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""A pretend chip for rehearsing the demo before the real one arrives.

It answers the same register commands as the chip. EVERYTHING IT REPORTS IS MADE UP FROM A MODEL:
 - ten ring speeds come from layout-extracted ngspice simulations (typical, 1.20 V, 27 C) of the
   previous version of the chip, scaled for the wires of the final layout;
   the other rings are library delays with the wires of a test layout, the adders library delays alone
 - the currents (0.211 mA per crowd ring, 0.628 mA per heavy ring), 1.7 ohm for the power switch and the
   common speed of linked rings (4.5 % below their average) come from ngspice with the IHP models. The wires
   in the tile (0.5 ohm) are estimated, and 1 nH, 0.3 ohm and 1 nF for the package and the rest of the chip
   are assumptions
 - the wires make the crowd rings differ by 0.5 % (estimated from the final layout), random mismatch adds
   0.53 % (simulated)

    python3 virtual_chip.py [chip number]         # numbers
    python3 virtual_chip.py show [chip number]    # the show in colour
"""
import math
import random
import time

import oscilloscope as s

# GHz, all estimated from simulation
SPEED = {91: 1.433, 0: 1.21, 90: 0.683, 64: 1.994, 65: 0.772, 67: 0.950, 68: 0.792, 69: 0.696, 70: 0.613, 71: 0.447, 72: 1.182, 73: 0.639,
         66: 0.407, 74: 0.525, 75: 0.498, 76: 0.764, 77: 0.442, 78: 0.475, 79: 1.077, 80: 1.279, 81: 1.417, 82: 1.299,
         83: 0.404, 84: 0.659, 85: 0.208, 86: 0.708, 87: 0.822, 88: 0.822}
R_SW, L_PK, R_PK, C_DIE = 2.2, 1.0e-9, 0.3, 1.0e-9
I_RING, I_HEAVY, LINKED = 0.211e-3, 0.628e-3, 0.955
STEP, LINE0, JITTER = 0.40, 0.95, 0.03          # ns: delay step, fixed part of the line, noise of an arrival


class VirtualPort:
    def __init__(self, chip=1, pace=0):
        self.pace = pace                                        # seconds per measurement, to look like the real board
        r = random.Random(chip)
        self.noise = random.Random(chip + 1000)
        self.corner = 1 + 0.04 * r.gauss(0, 1)                  # this chip is a bit faster or slower
        self.random = [1 + 0.0053 * r.gauss(0, 1) for _ in range(128)]     # transistors: different on every chip
        self.wires = [1 + x / 1e4 for x in s.LAYOUT] + [1] * 64             # wires: the same on every chip
        self.reg, self.last, self.n, self.hz = [0] * 4, 0, 0, 50000000
        self.known = None, 0                                    # the last scope window and its average speed

    # ---- pins ----
    def set(self, addr, data, wr):
        if wr and not self.last:
            if addr < 4:
                self.reg[addr] = data
            else:
                self.n = self.measure()
                time.sleep(self.pace)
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
        if slot < 64 and r1 & 32 and r1 & 15:                              # linked: one speed, a little below the average
            n = 8 * min(r1 & 15, 8)
            if slot < n:
                f = LINKED * sum(self.base(i) for i in range(n)) / n
        start = 0.0 if path else (LINE0 + STEP * tap) / self.corner      # when the crowd really starts
        if r3 & 128:                                                      # scope: one clock cycle in 32
            k, m, sub = r3 & 31, s.GATE // 32, 400
            setting = r1, r2, k, self.hz
            if self.known[0] != setting:
                mean = 0.0
                for i in range(sub):
                    t = (k - 16) * period + (i + 0.5) * period / sub - start
                    mean += (1 + s.SENS * (self.supply(t, period) if pulse else static)) / sub
                self.known = setting, mean
            edges = f * self.known[1] * period / 2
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
    words = sys.argv[1:]
    chip = int(words[-1]) if words and words[-1].isdigit() else 1
    note = "PRETEND CHIP number %d: every number below comes from a model, not from silicon" % chip
    if "show" in words:
        import show
        if sys.platform == "win32":
            __import__("os").system("")                 # switches the colours of a Windows window on
        show.run(VirtualPort(chip, 0.004), note)
        sys.exit()
    print(note + "\n")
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
