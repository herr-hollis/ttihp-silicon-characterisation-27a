![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# On-Chip Oscilloscope with Adaptive Clocking in 130 nm CMOS

**A chip in one Tiny Tapeout tile that watches its own power supply and rescues a signal when the supply droops.**

When many gates switch at once, the supply voltage inside a chip droops for a few nanoseconds. Gates get slower, and a signal can miss its deadline. Processors spend real effort on this problem. This chip makes such a droop on purpose and lets you:

1. **See it.** The chip traces its own supply droop, moving in steps of about 0.4 ns.
2. **Break it.** The droop makes a signal arrive too late.
3. **Rescue it.** An early-warning path feels the droop and the chip gives the signal more time.
4. **Lock it.** 64 ring oscillators run at 64 different speeds. One bit links them, and all 64 run at one speed.

You can also hear every kind of gate as a tone. All its circuits are standard logic cells, designed with open-source tools, on the open IHP SG13CMOS5L 130 nm CMOS process.

> **Status: pre-silicon.** The design is simulated and not yet manufactured. No number in this repository is a chip measurement.

## What is inside

| Block | What it does |
|---|---|
| 64 crowd rings | together: a load for the supply, and with the link on, 64 oscillators in step. One at a time: the effect of wiring and of random differences between transistors |
| 27 other rings and adder loops | speed of 12 more cell types, 3 inverter sizes, fanout, stage count, and 7 adders of 5 kinds (ripple and Kogge-Stone at 8 and 16 bits) |
| Supply scope | counts a ring during one clock cycle in every 32 while a delay line shifts the start of the load |
| Path test and reflex | checks whether an edge arrives within one clock period, with a warning path and extra time on demand |
| Counter | 24 bits, one count per two ring cycles. One count is about 1 part in a million for the reference ring at 50 MHz |
| Sound output | ring frequency divided by 2,097,152 on `uio[7]` |

Pins, registers and the list of rings are in [docs/info.md](docs/info.md).

## See the demo without a chip

With Icarus Verilog, cocotb and GTKWave:

    cd test
    pip install -r requirements.txt
    make SHOW=yes
    gtkwave tb.vcd showcase.gtkw

One screen shows the droop, the late signal, the rescue and the rings. Click into the part `APART` or `IN STEP` and zoom in to see eight rings drift apart or run in step. Gate delays and the supply in this simulation are assumptions.

The scripts for the real demo board run against a pretend chip too:

    python3 board/virtual_chip.py show

![Four screens of the show: the supply droop, late signals and their rescue, 64 rings without and with the link, and the fastest ring with a gold star](board/show.png)

*Rehearsal with the pretend chip. Every number in this picture comes from a model, none from silicon.*

## Run the tests

    cd test
    make

The tests simulate the complete chip: every ring alone, crowd size, link, supply scope, delay line, path test, reflex, sound output and the script for the demo board. After layout, GitHub repeats the main checks on the netlist of the finished chip. The transistor-level check is in [sim/supply_sim.py](sim/supply_sim.py) and runs in IIC-OSIC-TOOLS.

## When you have a board from this shuttle

Every board of the shuttle carries this tile, so you can measure your own chip:

1. Copy two scripts to the board: `mpremote cp board/oscilloscope.py board/show.py :`
2. Open the [Tiny Tapeout Commander](https://commander.tinytapeout.com), connect, and open the REPL tab.
3. Type

       import show
       show.run()

The chip draws its own pictures there, no other program is needed. A red LED with a 1 kohm resistor from `uio[6]` to GND lights up while signals are late, and a passive piezo buzzer or the Audio Pmod on `uio[7]` lets you hear the droop.

The act "your turn" prints the speeds of your chip on two lines. Please post them in an issue. The wiring of the 64 rings is the same on every chip, so it cancels when two chips are compared, and what remains are the random differences between transistors.

## How the rings are placed

Every ring is a small block of gates placed by hand ([make_placement.py](make_placement.py) writes [src/placement.cfg](src/placement.cfg)). The 64 crowd rings use one pattern, repeated 64 times, and each ring sits next to the ring it is linked to. Without this, the layout tool spread the gates of some rings over a tile that is about 90 % full. In that layout, rings with the same gates differed by up to 45 % in estimated speed, and the link could no longer hold all 64 in step. The gates between the rings and the counter are placed by hand too. The tool places all other gates.

## How a ring reaches the counter

All rings share one counter, so a ring signal passes several gates on its way there. A gate with several inputs does not pass rising and falling edges equally fast. In an earlier version, a plain tree of NAND and NOR gates, every gate made the same half of the signal shorter. A transistor-level simulation showed that nothing was left of the pulses of a fast ring. The normal digital tests cannot see this, because they treat both edges alike.

The read-out now has a row of select gates in the middle. They turn the resting level around, so the gates behind them give back what the gates before them took. In a transistor-level simulation ([sim/supply_sim.py](sim/supply_sim.py)) the counter follows the crowd rings and the fastest other rings in all 28 cases, from slow transistors at 1.08 V and 125 C to fast ones at 1.32 V and -40 C. The shortest pulse on the way keeps 69 % of its length. The tests now use separate delays for rising and falling edges, and their counter ignores pulses that are too short.

The timing check after layout covers the counter too, at the speed of the fastest ring ([src/signoff.sdc](src/signoff.sdc)). In the slowest case the counter can follow 2.1 GHz, while the fastest ring runs at about 1.3 GHz.

## How the link is switched off

With the link off, every ring should run as if it were alone. In an earlier version the link gate ignored the neighbour logically, but the neighbour's signal still reached one of its transistors. A transistor-level simulation showed that this was enough to pull the rings into step, even with the link off. Now each ring has a small extra gate that only sends its signal to the next ring while the link is on. In the same simulation (8 rings, IHP models) the rings now keep their own speeds with the link off, and with the link on they run at one speed with their edges within 7 ps of each other.

## Background and related work

- AMD engineers described a clock that adapts to supply droop in the 28 nm Steamroller processor: A. Grenat and others, ISSCC 2014 ([doi:10.1109/ISSCC.2014.6757358](https://doi.org/10.1109/ISSCC.2014.6757358)), and K. Wilcox and others, IEEE Journal of Solid-State Circuits, 2015 ([doi:10.1109/JSSC.2014.2357428](https://doi.org/10.1109/JSSC.2014.2357428)). The reflex here is a one-path model of that idea. AMD's Zen server chip has a ring oscillator in every core as a voltmeter, and a clock stretcher against fast dips: N. Beck and others, ISSCC 2018 ([doi:10.1109/ISSCC.2018.8310173](https://doi.org/10.1109/ISSCC.2018.8310173)).
- On-chip oscilloscopes are an established idea. Y. Zheng and K. L. Shepard built sampling oscilloscopes into a chip in 2003 ([doi:10.1109/TVLSI.2003.812313](https://doi.org/10.1109/TVLSI.2003.812313)). S. Pant and D. Blaauw measured supply noise with a digital on-chip oscilloscope that samples a repeated event, in 0.13 µm CMOS, in 2008 ([doi:10.1109/ESSCIRC.2008.4681810](https://doi.org/10.1109/ESSCIRC.2008.4681810)). Y. Ogasahara and others captured supply-noise waveforms with a gated ring oscillator made of standard cells in 2009 ([doi:10.1109/JSSC.2009.2020192](https://doi.org/10.1109/JSSC.2009.2020192)). T. Uezono and others rebuilt a supply waveform from a time-sliced ring oscillator in 2010 ([doi:10.1587/transele.E93.C.324](https://doi.org/10.1587/transele.E93.C.324)). X. Wang and others reconstruct a transient supply dip with a ring oscillator, 2017 ([doi:10.1109/TCAD.2016.2608885](https://doi.org/10.1109/TCAD.2016.2608885)).
- Other Tiny Tapeout projects explore parts of the same subject. Supply droop: [rcyaon/droop-detector](https://github.com/rcyaon/droop-detector), [bbawj/tt-voltage-profile](https://github.com/bbawj/tt-voltage-profile) and [Kyrylo-Nazarevych/sxa1](https://github.com/Kyrylo-Nazarevych/sxa1). Warning before a timing error: [deeksha5334/tt-timing-margin-sensor](https://github.com/deeksha5334/tt-timing-margin-sensor). Speed of gates: [Parv-B/tt-binner](https://github.com/Parv-B/tt-binner). Coupled ring oscillators: [Ryan-hasi/tt-ising-machine](https://github.com/Ryan-hasi/tt-ising-machine).

## Files

| Folder | Content |
|---|---|
| `src/` | the chip: gate wrappers, rings, adders, core and top module, and the settings for layout and checks |
| `test/` | RTL tests with a simple supply model, the demo for GTKWave, and a gate-level test of the finished layout |
| `board/` | scripts for the demo board: `oscilloscope.py` measures, `show.py` draws, and `virtual_chip.py` is the pretend chip |
| `sim/` | transistor-level simulation of the supply, the read-out, the crowd and the link |
| `docs/` | datasheet |
| `macros/` | silicon art |
| `make_placement.py` | places the gates of the rings by hand |

Made by Hollis Francis. License: Apache 2.0.
