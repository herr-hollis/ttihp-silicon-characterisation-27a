<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

Logic gates slow down when their supply voltage droops, and the supply droops when many gates switch at once. This chip makes such a droop on purpose, watches it, shows the failure it can cause, and prevents that failure. It also pulls 64 ring oscillators into step. Everything is built from standard logic cells.

This is a pre-silicon design. No chip has been measured yet, and every number below comes from simulation or is an estimate.

**The rings.** A ring oscillator is a loop of gates that chases its own signal, so its frequency shows how fast its gates are. The chip holds 92 of them. One is selected with `sel`, and only that one runs. It is divided by 2 and counted during 65,536 clock cycles (1.31 ms at 50 MHz):

`frequency = 2 x count x f_clk / 65,536`

| sel | Oscillator |
|---|---|
| 0 to 63 | the crowd: 64 rings of 2 small NAND2 and 9 inverters |
| 64, 65, 66 | inverter rings with 5, 21 and 41 stages |
| 67 to 72 | rings of NAND2, NOR2, NAND3, AND-OR-INVERT, XOR2 and buffer cells |
| 73 | inverter ring with a fanout of 3 |
| 74 to 79 | rings of NAND4, NOR3, MUX2, XNOR2, A22OI and AND2 cells |
| 80, 81, 82 | rings of small (`inv_1`), medium (`inv_4`) and large (`inv_8`) inverters |
| 83 to 88 | six adders closed into loops through their carry: ripple 8, carry-select 8, ripple 16, carry-skip 8, Brent-Kung 8, Kogge-Stone 8 |
| 89 | the delay line, closed into a ring to measure its own steps |
| 90 | 16-bit Kogge-Stone adder in the same kind of loop |
| 91 | the reference ring: 1 NAND2 and 10 inverters |
| 92 to 127 | nothing runs, the count stays 0 |

**The crowd.** The 64 crowd rings have the same gates, placed by hand in the same pattern. The layout tool still draws the wires of each ring a little differently. That makes their speeds differ by about 0.5 % (standard deviation, estimated from the extracted wires of the final layout), the same way on every chip. Random differences between transistors add about 0.5 % (simulated), different on every chip. Switched on together, in steps of 8, the rings load the supply. Eight extra rings with large inverters (`heavy`) load it further. In ngspice with the IHP models the crowd draws 13.5 mA and the heavy rings 5.0 mA more. The supply of the tile then dips by 25 mV with the crowd (simulated with 8 rings on an eighth of the supply) and by an estimated 33 mV with both. Most of it is lost in the power switch of the tile (1.7 ohm). The wires inside the tile add some millivolts.

**The link.** With `link` = 1 each crowd ring listens to its neighbour: its link gate, one of the two NAND2, falls when the later of the two edges arrives and rises when the earlier one arrives. That pulls the edges together in every cycle, so all rings that run together settle at one common speed, 4.5 % below their average in ngspice (8 rings). Set `link` while the rings are at rest, then start them. With `link` = 0 a small gate stops the signal between the rings, and every ring keeps its own speed (checked in ngspice too). In a simple model of 64 rings the link still held when one ring was 40 % slower than the rest.

**The supply scope.** With `pulse` = 1 the crowd is off for 16 clock cycles and on for 16, over and over, as long as a measurement runs. With `win` = 1 the selected ring is counted only during clock cycle `k` of every 32, so the count gives its average speed in that one cycle. The crowd is told to start when window 16 opens. A delay line moves that start by `tap` steps of about 0.4 ns. Reading the count for each step and taking differences gives the supply voltage against time, much finer than the clock allows. Use a sensor ring that is not in the crowd, for example 64.

**The path test.** With `path` = 1 an edge is sent through the same delay line and must arrive within one clock period. If it is late, `uio[6]` goes high, and the ring is counted only while the last edge was late. The count divided by the count of a normal measurement is the share of late edges. A crowd slows the path, so a path that just works alone can fail when the crowd starts.

**The reflex.** A second path that is one delay step longer fails first and gives an early warning. With `reflex` = 1 a warning gives the next two edges three more delay steps before they are checked. Two, because rising and falling edges are not equally fast. This is a one-path model of adaptive clocking, a method that processors use against supply dips.

**The sound.** With `free` = 1 the counter never stops and `uio[7]` carries the ring frequency divided by 2,097,152, an audible tone. A crowd makes the pitch sag.

**Registers.** Put the address on `uio[4:2]` and the data on `ui[7:0]`, then raise `uio[5]`. Keep both still from 25 ns before the pulse until 25 ns after it.

| Address | Bits |
|---|---|
| 0 | `[7]` on, `[6:0]` sel |
| 1 | `[7]` pulse, `[6]` free, `[5]` link, `[4]` heavy, `[3:0]` crowd size in groups of 8 rings (0 to 8) |
| 2 | `[7]` reflex, `[6]` path, `[5:0]` tap |
| 3 | `[7]` win, `[4:0]` k |
| 4 to 7 | start a measurement (data ignored). Use 7: the outputs then show the ID and hold still while the rings run |

`uo[7:0]` shows count bits 7:0, 15:8 and 23:16 at addresses 0, 1 and 2, and the ID `0x53` at address 3. After reset everything is off.

**Expected speeds.** From ngspice with the IHP SG13CMOS5L models and the extracted layout of the previous version of this chip, scaled for the wires of the final layout. The range covers slow to fast transistors, 1.08 to 1.32 V and -40 to 125 C. Simulation and estimate, not measurement. The crowd rings are about 15 % slower than the reference ring because two of their gates are weaker. The gates of ring 64 are set apart on purpose, so that the counter can follow it.

| sel | Ring | Typical (GHz) | Range (GHz) | Tone (Hz) |
|---|---|---|---|---|
| 91 | inverter, 11 stages (reference) | 1.43 | 0.90 to 2.15 | 683 |
| 64 | inverter, 5 stages | 1.99 | 1.25 to 2.99 | 951 |
| 65 | inverter, 21 stages | 0.77 | 0.49 to 1.16 | 368 |
| 67 | NAND2 | 0.95 | 0.59 to 1.41 | 453 |
| 68 | NOR2 | 0.79 | 0.50 to 1.22 | 378 |
| 69 | NAND3 | 0.70 | 0.43 to 1.04 | 332 |
| 70 | AND-OR-INVERT | 0.61 | 0.39 to 0.92 | 292 |
| 71 | XOR2 | 0.45 | 0.28 to 0.68 | 213 |
| 72 | buffer | 1.18 | 0.73 to 1.80 | 564 |
| 73 | inverter, fanout 3 | 0.64 | 0.41 to 0.95 | 304 |

**Limits.** The scope sees the supply of this tile only, averaged over the ring. The delay line shares the supply, so the time axis stretches slightly during a droop. Millivolts are calculated from the simulated sensitivity of the ring (its speed falls by 1.7 % for every 10 mV) and should be calibrated with a known supply. Change `tap` for ring 89 only while the ring is off, because a change on the run can leave several edges in the loop.

## How to test

Copy two scripts to the Tiny Tapeout demo board (`mpremote cp board/oscilloscope.py board/show.py :`), open the REPL tab of the Tiny Tapeout Commander and type:

    import show
    show.run()

The chip then draws its own pictures in colour: the droop, the late signals and their rescue, the 64 rings with and without the link, and the fastest ring of your chip. The same measurements as plain numbers:

    import oscilloscope as s
    c = s.connect()
    s.gates(c)            # speed of every kind of gate
    s.droop(c)            # the supply droop when the crowd starts
    s.breaking_point(c)   # which paths are late, without and with the reflex
    s.in_step(c)          # 64 rings with 64 speeds, then linked: one speed
    s.id_card(c)          # the speeds of your chip, to compare with other boards
    s.sing(c)             # every gate as a tone

By hand: at address 3 the output is `0x53`, which looks like a question mark on the 7-segment display. Write `0xDB` to address 0 (reference ring on), write anything to address 7, wait until `uio[0]` is high and read addresses 0, 1 and 2. At 50 MHz the count should be near 940,000 for a typical chip.

Without a chip: `make SHOW=yes` in `test` simulates the demo and `gtkwave tb.vcd showcase.gtkw` shows it. `python3 board/virtual_chip.py show` rehearses the show with a pretend chip.

## External hardware

None needed. The Tiny Tapeout Audio Pmod on the bidirectional port, or a passive piezo buzzer, plays the sound output (`uio[7]`). A red LED with a 1 kohm resistor from `uio[6]` to GND lights up while signals are late.
