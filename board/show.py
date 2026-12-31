# SPDX-FileCopyrightText: © 2026 Hollis Francis
# SPDX-License-Identifier: Apache-2.0
"""The chip draws its own pictures, in colour, in the REPL tab of the Tiny Tapeout Commander.

Copy oscilloscope.py and show.py to the demo board. Then type in the REPL:

    import show
    show.run()            # all acts, one after the other

or one act at a time:

    c = show.start()
    show.see(c)           # the supply droop, drawn while the chip measures it
    show.rescue(c)        # late signals, and the reflex that rescues them
    show.lock(c)          # the 64 rings on the silicon: 64 speeds, then one
    show.lottery(c)       # the fastest ring of this chip gets a gold star
    show.card(c)          # two lines about this chip, to compare with other boards
    show.hear(c)          # the droop as a siren on uio[7]
    show.touch(c)         # a finger on the chip slows the rings

The window needs 80 columns and 24 lines. No extra part is needed. Two are nice to have: a red LED with a 1 kohm
resistor from uio[6] to GND lights up while signals are late, and a passive piezo buzzer from uio[7] to GND, or the
Tiny Tapeout Audio Pmod, plays the rings.

On a computer, to rehearse:  python3 virtual_chip.py show
"""
import math
import sys
import time

import oscilloscope as s

OFF = "\x1b[0m"
BOLD = "\x1b[1m"
# numbers of the 256 colours that terminals know
DEPTH = (25, 61, 97, 133, 169, 205, 209, 215, 221, 227)          # small droop to big droop
PACE = (21, 27, 33, 75, 153, 255, 223, 216, 209, 203, 196)       # slow to fast
GREEN, AMBER, RED, GOLD, SILVER = 34, 214, 160, 220, 250


# ---- drawing ----
def put(text):
    print(text, end="")
    if hasattr(sys.stdout, "flush"):
        sys.stdout.flush()


def ink(colour, text):
    return "\x1b[38;5;%dm%s%s" % (colour, text, OFF)


def tile(colour, text):
    return "\x1b[48;5;%dm\x1b[38;5;%dm%s%s" % (colour, 231 if colour in (21, 27, 160, 196) else 16, text, OFF)


def title(name, *text):
    put("\x1b[2J\x1b[H" + BOLD + name + OFF + "\n" + "\n".join(text) + "\n\n")


class Picture:
    """Empty lines that are filled later, in any order. The cursor always waits on the line below them."""

    def __init__(self, lines):
        self.lines = lines
        put("\n" * lines)

    def at(self, line, column, text):
        up = self.lines - line
        put("\x1b[%dA\x1b[%dG%s\r\x1b[%dB" % (up, column + 1, text, up))


def now():
    return time.ticks_ms() / 1000 if hasattr(time, "ticks_ms") else time.time()


# ---- the acts ----
def see(c, lines=12, full=60, left=8):
    """The supply voltage of the tile while the crowd starts, one column per moment."""
    points = s.droop_points(c)
    t, mv = next(points)                                # this also sets the clock
    title("SEE IT", "At time 0 the load wakes up: 64 rings and 8 bigger ones. The supply voltage",
          "dips, and the chip draws the dip itself, from the inside.")
    p = Picture(lines + 3)
    p.at(0, 0, "   0 mV " + "_" * 54)
    p.at(lines, 0, " %d mV" % -full)
    out, x, mark = [], left, 20 * math.ceil(t / 20)
    while True:
        out.append((t, mv))
        half = min(2 * lines, max(0, int(-mv * 2 * lines / full + 0.5)))
        for i in range((half + 1) // 2):
            p.at(1 + i, x, ink(DEPTH[i * len(DEPTH) // lines], "█" if half >= 2 * i + 2 else "▀"))
        if t >= mark:
            p.at(lines + 1, x, "|")
            p.at(lines + 2, x - 1, "%d%s" % (mark, " ns" if mark else ""))
            mark += 20
        x += 1
        try:
            t, mv = next(points)
        except StopIteration:
            break
    deep = min(out, key=lambda q: q[1])
    late = [mv for t, mv in out if t > 30]
    print("Deepest: %.0f mV below normal, %.0f ns after the start. After 30 ns: %.0f mV." % (
        -deep[1], deep[0], -sum(late) / len(late)))
    print("The voltmeter is a ring oscillator. AMD's Zen server chip has one in every core.\n")
    return out


def verdict(share):
    if share < 0.01:
        return tile(GREEN, " in time  ")
    return tile(RED, " TOO LATE ") if share > 0.99 else tile(AMBER, "%3.0f %% late" % (100 * share))


def rescue(c, taps=range(34, 64), seconds=3):
    """Which signals are late, for every path length and load, without and with the reflex. Then one path live."""
    c.fit_clock()
    title("BREAK IT, RESCUE IT", 
          "A signal has one clock period, %.1f ns, to run through a chain of gates." % (1e9 / c.hz),
          "To the right the chain gets longer, further down the load grows. X: too late.")
    p = Picture(12)
    p.at(0, 12, "without help")
    p.at(0, 46, "with the reflex (adaptive clock)")
    p.at(11, 12, "%d steps%s%d" % (taps[0], " " * 20, taps[-1]))
    rows = []
    for level in range(10):
        p.at(1 + level, 0, "64+8 rings" if level == 9 else "%4d rings" % (8 * level))
        full = load(c, min(level, 8), level == 9)
        rows.append([])
        for reflex in (0, 1):
            row = [late(c, tap, reflex, full) for tap in taps]
            rows[-1].append(row)
            p.at(1 + level, 12 + 34 * reflex, "".join(
                tile(GREEN, ".") if q < 0.01 else tile(RED, "X") if q > 0.99 else tile(AMBER, "x") for q in row))
    # the path that the load breaks and the reflex saves
    gain = [b - a - r for a, b, r in zip(rows[0][0], rows[9][0], rows[9][1])]
    good = [i for i in range(len(taps)) if gain[i] > max(gain) - 0.01]
    tap = taps[good[len(good) // 2]]
    print("\nNow live, a chain of %d steps. A red LED on uio[6] shows the same." % tap)
    for text, level, heavy, reflex in (("the load sleeps", 0, False, 0), ("64 + 8 rings run", 8, True, 0),
                                       ("the same load, with the reflex", 8, True, 1)):
        full = load(c, level, heavy)
        end, n, total = now() + seconds, 0, 0.0
        while n == 0 or now() < end:
            total += late(c, tap, reflex, full)
            n += 1
        print("  %-32s %s" % (text, verdict(total / n)))
    print()
    c.quiet()
    c.clock(50000000)
    return rows, tap


def load(c, level, heavy):
    """Sets the load. Returns the count of the sensor ring, which is what a path that is always late would give."""
    c.write(3, 0)
    c.write(2, 0)
    c.crowd(level, heavy)
    c.ring(s.INV5)
    return c.count()


def late(c, tap, reflex, full):
    """Share of late arrivals for a path of this many delay steps."""
    c.write(2, 0x40 | reflex << 7 | tap)
    return min(1.0, c.count() / full)


def ring_at(line, column):
    """Number of the crowd ring at this place on the chip, line 0 is the top. The link runs through them like a
    snake."""
    if column == 0:
        return 15 - line
    if column == 3:
        return 32 + line
    if line < 8:
        return 16 + line if column == 1 else 31 - line
    return 48 + line if column == 1 else 63 - line


def speed_tile(percent):
    return tile(PACE[max(0, min(10, int(5.5 + 5 * percent / 1.25)))], " %+.1f " % percent)


def lock(c):
    """The 64 rings where they sit on the chip, first free, then linked. All in % from the mean of the free rings."""
    title("LOCK IT", "64 ring oscillators, all running, drawn where they sit on the silicon.",
          "Numbers: speed in % from the mean. One bit links every ring to the next one.")
    p = Picture(17)
    counts, mean = [], 0
    for link in (False, True):
        c.write(0, 0)
        c.write(2, 0)
        c.write(3, 0)
        c.crowd(0, link=link)                           # the link is set while the rings rest
        c.crowd(8, link=link)

        def count(i):
            c.write(0, 0x80 | i)
            return c.count()

        if not link:
            mean = sum(count(i) for i in range(64)) / 64
        p.at(0, 28 * link + 8, "link on" if link else "link off")
        n = [0] * 64
        for line in range(16):
            for column in range(4):
                i = ring_at(line, column)
                n[i] = count(i)
                p.at(1 + line, 28 * link + 6 * column, speed_tile(100 * (n[i] / mean - 1)))
        counts.append(n)
        lo, hi = min(n), max(n)
        for line, text in enumerate(("link on" if link else "link off", "%.4f to %.4f GHz" % (
                2e-9 * lo * c.hz / s.GATE, 2e-9 * hi * c.hz / s.GATE), "spread %.4f %%" % (100 * (hi / lo - 1)),
                "counts differ by %d" % (hi - lo), "in %d" % hi)):
            p.at(4 + 6 * link + line, 56, BOLD + text + OFF if line == 0 else text)
    print()
    c.quiet()
    return counts


def lottery(c):
    """The same gates 64 times, but no two rings are equally fast. Gold star for the fastest, silver for the next."""
    title("THE SILICON LOTTERY", "The same ring 64 times, now one after the other. No two are equally fast.",
          "AMD's Ryzen Master marks a processor's best core with a gold star. So do we.")
    p = Picture(16)
    f = [c.freq(i) for i in range(64)]
    mean = sum(f) / 64
    order = sorted(range(64), key=lambda i: -f[i])
    for line in range(16):
        for column in range(4):
            i = ring_at(line, column)
            p.at(line, 6 * column, tile(GOLD if i == order[0] else SILVER, "  ★   ") if i in order[:2] else
                 speed_tile(100 * (f[i] / mean - 1)))
    luck = [1e4 * (x / mean - 1) - y for x, y in zip(f, s.LAYOUT)]
    middle = sum(luck) / 64
    spread = (sum((x - middle) ** 2 for x in luck) / 63) ** 0.5 / 100
    for line, text in ((2, BOLD + "ring %d wins" % order[0] + OFF),
                       (3, "%.4f GHz, %+.1f %% from the mean" % (f[order[0]], 100 * (f[order[0]] / mean - 1))),
                       (4, "ring %d comes second, ring %d last" % (order[1], order[-1])),
                       (7, "Some of this comes from the wires and is"),
                       (8, "the same on every chip. The rest is luck:"),
                       (9, "random differences between transistors,"),
                       (10, "%.2f %% per ring on this chip." % spread)):
        p.at(line, 30, text)
    print()
    c.quiet()
    return f


def card(c):
    """Two lines about this chip, to post and to compare."""
    title("YOUR TURN", "Every board of this shuttle carries this chip too. Run show.card(c) on yours",
          "and post the two lines. show.versus(\"line 2 here\", \"line 2 there\") compares.")
    f = s.id_card(c)
    print()
    return f


def versus(mine, other):
    """Compares two chips. Give it the second line of both cards, as text."""
    a, b = [[1 + int(x) / 1e4 for x in text.split(":")[-1].split()] for text in (mine, other)]
    sd = s.compare(a, b)
    print("Winners: ring %d here, ring %d there. Random differences: %.2f %% per ring." % (
        a.index(max(a)), b.index(max(b)), sd))
    return sd


def hear(c, times=4):
    """The reference ring as a tone on uio[7]. The pitch sags while the crowd runs."""
    calm, tired = c.freq(s.REF), c.freq(s.REF, 8, True)
    title("HEAR IT", "The reference ring as a tone on uio[7]: %.0f Hz alone, %.0f Hz under load." % (
        calm * 1e9 / 2 ** 21, tired * 1e9 / 2 ** 21),
        "The droop costs %.1f semitones." % (12 * math.log(calm / tired) / math.log(2)))
    c.crowd(free=True)
    c.ring(s.REF)
    for _ in range(times):
        for level in (0, 8):
            c.crowd(level, level > 0, free=True)
            put("load on  " if level else "load off ")
            time.sleep(0.8)
    print("\n")
    c.quiet()


def touch(c, seconds=30, repeat=100):
    """The speed of the reference ring against time. In simulation it falls by 0.03 % per degree."""
    title("TOUCH IT", "Put a finger on the chip. The warmer it gets, the slower the ring.",
          "One # is 0.01 % less speed, in simulation about a third of a degree.")
    first, end = c.freq(s.REF, repeat=repeat), now() + seconds
    while now() < end:
        change = 1e4 * (c.freq(s.REF, repeat=repeat) / first - 1)
        print("%+6.2f %%  %s" % (change / 100, "#" * max(0, min(60, int(0.5 - change)))))
    print()
    c.quiet()


# ---- all of it ----
def start(port=None):
    c = s.connect(port)
    print("The chip answers.")
    return c


def run(port=None, note=""):
    c = start(port)
    title("ON-CHIP OSCILLOSCOPE WITH ADAPTIVE CLOCKING", "One Tiny Tapeout tile that watches its own power supply.", note)
    try:
        for name, act in (("see it", see), ("break it, rescue it", rescue), ("lock it", lock),
                          ("the silicon lottery", lottery), ("your turn", card), ("hear it", hear),
                          ("touch it", touch)):
            if input("[Enter] %s   [s] skip > " % name).strip() != "s":
                act(c)
    finally:
        c.quiet()
