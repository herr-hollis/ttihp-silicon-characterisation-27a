# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""Drives the chip from the Tiny Tapeout demo board (MicroPython) or from a normal computer with the
pretend chip in virtual_chip.py.

On the board (copy this file there, then in the REPL):
    import oscilloscope as s
    c = s.connect()
    s.gates(c)            # the speed of every kind of gate
    s.droop(c)            # the supply droop when 64 rings wake up, one point every 1.5 ns or so
    s.breaking_point(c)   # which path lengths miss their deadline, without and with the reflex
    s.in_step(c)          # 64 rings with 64 speeds, then linked: one speed
    s.id_card(c)          # two lines about your chip: post them, compare them with other boards
    s.sing(c)             # every gate as a tone on uio[7] (Tiny Tapeout Audio Pmod)

show.py turns the same measurements into coloured pictures.
On a computer, to rehearse:  python3 virtual_chip.py
"""

NAMES = {0: "crowd ring 0", 91: "INV 11", 64: "INV 5", 65: "INV 21", 66: "INV 41", 67: "NAND2", 68: "NOR2", 69: "NAND3", 70: "AOI21",
         71: "XOR2", 72: "BUF", 73: "INV fanout 3", 74: "NAND4", 75: "NOR3", 76: "MUX2", 77: "XNOR2", 78: "A22OI",
         79: "AND2", 80: "INV x1", 81: "INV x4", 82: "INV x8", 83: "ripple adder 8", 84: "carry-select adder 8",
         85: "ripple adder 16", 86: "carry-skip adder 8", 87: "Brent-Kung adder 8", 88: "Kogge-Stone adder 8", 90: "Kogge-Stone adder 16"}
INV5, LINE, REF = 64, 89, 91
GATE = 65536
SENS = 1.73         # speed lost per volt of supply, 1/V, simulated for the sensor ring (INV-5) between 1.17 and 1.20 V
# How the wires make the 64 crowd rings differ, in 0.01 % from their mean, the same on every chip.
# An estimate from the wires of the final layout. What a real chip adds to it are its random transistors.
LAYOUT = (56, 65, 6, -13, 30, -12, 39, 61, 6, 23, -8, -4, -58, -61, -48, -20, 17, -6, -24, -55, -69, -144, -43, -37,
          -124, -69, -118, 79, -56, 40, 43, -12, 22, -41, 35, -2, 27, -14, 51, -50, 20, -76, 59, 62, 53, 32, 75, 19,
          45, 80, 55, 76, 34, 56, -90, 8, -11, -17, -9, 8, 37, -32, 32, -32)


class Chip:
    """The registers. `port` does the pin work: set(addr, data, wr), get(), done(), clock(hz)."""

    def __init__(self, port):
        self.port = port
        self.hz = port.clock(50000000)

    def write(self, addr, data):
        p = self.port
        p.set(addr, data, 0)
        p.set(addr, data, 1)
        p.set(addr, data, 0)

    def read(self, addr):
        self.port.set(addr, 0, 0)
        return self.port.get()

    def clock(self, hz):
        self.hz = self.port.clock(hz)
        return self.hz

    def count(self):
        """One measurement: 65,536 clock cycles."""
        self.write(7, 0)                         # 4 to 7 all start, but at 7 the outputs hold still (ID) while it counts
        for _ in range(200000):
            if self.port.done():
                return self.read(0) | self.read(1) << 8 | self.read(2) << 16
        raise RuntimeError("no answer: is the clock running?")

    def quiet(self):
        for a in range(4):
            self.write(a, 0)

    def ring(self, slot):
        self.write(0, 0)
        self.write(0, 0x80 | slot)

    def crowd(self, level=0, heavy=False, pulse=False, free=False, link=False):
        self.write(1, level | heavy << 4 | link << 5 | free << 6 | pulse << 7)

    def freq(self, slot, level=0, heavy=False, repeat=1):
        """Frequency of one ring in GHz, alone or with a crowd."""
        self.write(2, 0)
        self.write(3, 0)
        self.crowd(level, heavy)
        self.ring(slot)
        n = 0
        for _ in range(repeat):
            n += self.count()
        return 2 * n / repeat * self.hz / GATE / 1e9

    def step_ns(self):
        """Length of one delay step in ns. The tap changes only while the line is switched off."""
        t = []
        self.crowd()
        self.write(3, 0)
        for tap in (0, 63):
            self.write(0, 0)
            self.write(2, tap)
            self.write(0, 0x80 | LINE)
            t.append(GATE / self.hz / (2 * self.count()) * 1e9)
        self.write(0, 0)
        self.write(2, 0)
        return (t[1] - t[0]) / 126, t[0] / 2

    def fit_clock(self):
        """Slow chips have long delay steps and fast chips short ones. This picks the slowest clock whose
        period is not longer than 56 of the 63 steps, so the deadline is always within reach."""
        step, fixed = self.step_ns()
        for mhz in (20, 25, 30, 40, 50, 60, 66):
            if (1000 / mhz - fixed) / step <= 56:
                break
        self.clock(mhz * 1000000)
        return step, fixed


def id_card(c, f=None):
    """Two lines that describe a chip, to post and compare. Returns the speeds of the 64 crowd rings in GHz.
    The rings have the same gates but different wires. The wires are the same on every chip, so only
    compare() with a second chip shows the random differences between transistors.
    f: the speeds, if they have been measured already."""
    f = f or [c.freq(i) for i in range(64)]
    mean = sum(f) / 64
    print("INV %.4f GHz | NAND2 %.4f | NOR2 %.4f | crowd %.4f | clock %.3f MHz" % (
        c.freq(REF), c.freq(67), c.freq(68), mean, c.hz / 1e6))
    print("crowd rings 0 to 63, 0.01 % from their mean: " + " ".join("%d" % round(1e4 * (x / mean - 1)) for x in f))
    c.quiet()
    return f


def compare(a, b):
    """Random differences between the rings of two chips, in % (one standard deviation of one ring).
    a and b are lists from id_card. The wiring is common to both chips and cancels in the ratio."""
    r = [x / y for x, y in zip(a, b)]
    m = sum(r) / len(r)
    sd = (sum((x / m - 1) ** 2 for x in r) / (len(r) - 1)) ** 0.5
    return 100 * sd / 2 ** 0.5


def gates(c):
    out = {}
    for slot in sorted(NAMES):
        out[slot] = c.freq(slot)
        print("%-22s %.4f GHz" % (NAMES[slot], out[slot]))
    c.quiet()
    return out


def droop_points(c, level=8, heavy=True, repeat=20, sensor=INV5):
    """Supply droop after the crowd starts, point by point while the chip measures: (time in ns, change in mV).
    Time 0 is the moment the start signal leaves the delay line.

    Each reading is the average speed of the sensor ring over one clock period that starts d ns
    before or after the crowd does. Moving that window by one delay step changes the average by
    (speed at its end - speed at its start) x step / period, which gives the speed at its end.
    The sensor must not be a crowd ring: a ring that falls into step with the crowd reads wrong.
    """
    step, fixed = c.fit_clock()
    period = 1e9 / c.hz
    c.crowd(level, heavy, pulse=True)
    c.ring(sensor)

    def window(k, tap, n):
        c.write(3, 0x80 | k)
        c.write(2, tap)
        total = 0
        for _ in range(n):
            total += c.count()
        return total / n

    rest = window(12, 0, 4 * repeat)                    # long after the crowd stopped, before it starts
    grid = []                                           # (end of window after the start of the crowd, average)

    def average(end):
        """Reading of the window that ends at this time, by straight lines between the readings."""
        if end <= grid[0][0]:
            return 1.0
        for i in range(len(grid) - 1):
            (a, x), (b, y) = grid[i], grid[i + 1]
            if a <= end <= b:
                return x + (y - x) * (end - a) / (b - a)
        return grid[-1][1]

    n = int(period / (4 * step) + 0.5)                  # points per clock period, so windows fit the grid
    h = period / n
    speed, start = [1.0] * n, None
    for k in (15, 16, 17, 18):
        for tap in range(min(63, int(period / step + 0.999)), -1, -1):
            end = (k - 15) * period - tap * step - fixed
            if grid and end <= grid[-1][0] + 0.3 * step:
                continue
            grid.append((end, window(k, tap, repeat) / rest))
            if start is None:
                start = -h * int(-end / h)
            while start + h <= grid[-1][0]:
                x = speed[-n] + (average(start + h) - average(start)) * n
                speed.append(x)
                yield start + h / 2, 1000 * (x - 1) / SENS
                start += h
    c.quiet()
    c.clock(50000000)


def droop(c, level=8, heavy=True, repeat=20, sensor=INV5, show=True):
    """The same as a list. Prints it as numbers and bars."""
    out = []
    for t, mv in droop_points(c, level, heavy, repeat, sensor):
        out.append((t, mv))
        if show:
            print("%7.2f ns %7.1f mV  %s" % (t, mv, "#" * max(0, int(-mv + 0.5))))
    return out


def breaking_point(c, show=True, taps=range(28, 64), levels=range(10)):
    """Share of late arrivals for every path length and crowd size, without and with the reflex.
    Level 9 is the full crowd plus the heavy rings. Returns {reflex: [[share for each tap] for each level]}."""
    out = {}
    step, fixed = c.fit_clock()
    if show:
        print("clock %.1f MHz, one step is %.3f ns" % (c.hz / 1e6, step))
    for reflex in (0, 1):
        rows = []
        for level in levels:
            c.write(3, 0)
            c.write(2, 0)
            c.crowd(min(level, 8), level == 9)
            c.ring(INV5)
            full = c.count()                            # what a test that always misses would count
            row = []
            for tap in taps:
                c.write(2, 0x40 | reflex << 7 | tap)
                row.append(min(1.0, c.count() / full))
            rows.append(row)
            if show:
                print("crowd %d%s  %s" % (min(level, 8), "+" if level == 9 else " ",
                                          "".join("." if m < 0.01 else "X" if m > 0.99 else "x" for m in row)))
        if show:
            print("^ with the reflex\n" if reflex else "^ without the reflex: . in time, X late\n")
        out[reflex] = rows
    c.quiet()
    c.clock(50000000)
    return out


def in_step(c, rings=64, show=True):
    """Speed of every crowd ring in GHz while the crowd runs, first apart and then linked to its neighbour.
    The rings always start from rest with the link already set."""
    out = []
    for link in (False, True):
        c.write(0, 0)
        c.write(2, 0)
        c.write(3, 0)
        c.crowd(0, link=link)
        c.crowd(rings // 8, link=link)
        f = []
        for i in range(rings):
            c.write(0, 0x80 | i)
            f.append(2 * c.count() * c.hz / GATE / 1e9)
        out.append(f)
        if show:
            lo, hi = min(f), max(f)
            print("%-6s slowest %.5f GHz, fastest %.5f GHz, spread %.4f %%" % (
                "linked" if link else "apart", lo, hi, 100 * (hi - lo) / hi))
            for row in range(0, rings, 8):
                print("   " + " ".join("%.4f" % x for x in f[row:row + 8]))
    c.quiet()
    return out


def sing(c, seconds=1.0, sleep=None):
    """Plays every gate as a tone on uio[7], first alone and then with the whole crowd running."""
    if sleep is None:
        import time
        sleep = time.sleep
    for slot in sorted(NAMES):
        f = c.freq(slot)
        print("%-22s %6.1f Hz" % (NAMES[slot], f * 1e9 / 2097152))
        c.crowd(free=True)
        c.ring(slot)
        sleep(seconds)
        c.crowd(level=8, heavy=True, free=True)         # hear the pitch sag
        sleep(seconds / 2)
    c.quiet()


class BoardPort:
    """Pins of the Tiny Tapeout demo board, through its MicroPython library (ttboard)."""

    def __init__(self):
        import ttboard.log as log
        from ttboard.demoboard import DemoBoard
        from ttboard.mode import RPMode
        log.basicConfig(level=log.WARN)                 # no message in the pictures at every change of the clock
        tt = self.tt = DemoBoard.get()
        tt.mode = RPMode.ASIC_RP_CONTROL
        tt.shuttle.tt_um_herrhollis_si_characterisation.enable()
        tt.ui_in.value = 0
        tt.uio_in.value = 0
        tt.uio_oe_pico.value = 0b00111100               # uio[5:2] go to the chip, the rest come back
        tt.reset_project(True)
        tt.clock_project_PWM(50000000)
        tt.reset_project(False)

    def set(self, addr, data, wr):
        self.tt.ui_in.value = data
        self.tt.uio_in.value = addr << 2 | wr << 5

    def get(self):
        return int(self.tt.uo_out.value)

    def done(self):
        return int(self.tt.uio_out.value) & 1

    def clock(self, hz):
        self.tt.clock_project_PWM(hz)
        return self.tt.auto_clocking_freq


def connect(port=None):
    c = Chip(port or BoardPort())
    c.quiet()
    who = c.read(3)
    if who != 0x53:
        raise RuntimeError("expected ID 0x53, got 0x%02X" % who)
    return c
