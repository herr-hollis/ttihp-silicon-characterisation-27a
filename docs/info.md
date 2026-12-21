<!---
This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections. You can also include images in this folder and reference them in the markdown.
-->

## How it works

The chip measures how fast simple logic runs in silicon. It holds a bank of 52 oscillators and adder loops, plus a tapped delay line that shows the waveform of four of them. Only one is measured at a time, chosen by `osc_sel` (6 bits). The selected oscillator drives a 12-stage divide-by-2 chain and a 16-bit counter. A gate window of 65,536 clock cycles (1.31 ms at 50 MHz) is opened by `gate_start`. When it closes, the count is read from `uo_out`.

The oscillator frequency is `count x divider / (65,536 / f_clk)`. With the /64 tap, divider = 64. Very fast loops can overflow the 16-bit counter at /64: use a larger divider tap (`div_sel`) for them.

| osc_sel | Oscillator |
|---|---|
| 0 | 11-stage inverter ring (reference) |
| 1 to 16 | 16 identical 11-stage inverter rings (mismatch array: differences show random variation across the die) |
| 34 to 41 | 8 more identical 11-stage inverter rings (the mismatch array has 24 rings in all) |
| 17 | 5-stage inverter ring |
| 18 | 21-stage inverter ring (rings 17, 0 and 18 give the delay per stage from the frequency versus stage count) |
| 19 | 11-stage NAND2 ring |
| 20 | 11-stage NOR2 ring |
| 21 | 8-bit ripple-carry adder, carry-in to carry-out loop |
| 22 | 8-bit carry-select adder, carry-in to carry-out loop |
| 23 | 16-bit ripple-carry adder, lowest operand bit to carry-out loop |
| 24 | 8-bit carry-skip adder, same loop |
| 25 | 8-bit Brent-Kung adder, same loop |
| 26 | 8-bit Kogge-Stone adder, same loop |
| 27 | aging ring A (11-stage inverter ring, also runs on `stress_en`) |
| 28 | aging ring B (identical, runs only when `ring_en` = 1) |
| 29 | 11-stage NAND3 ring |
| 30 | 11-stage AND-OR-INVERT ring |
| 31 | NAND2 plus 10 XOR2 stages used as inverters |
| 32 | NAND2 plus 5 buffers |
| 33 | 11-stage inverter ring with a fanout of 3 on every stage |
| 42 | 11-stage NAND4 ring |
| 43 | 11-stage NOR3 ring |
| 44 | NAND2 plus 5 MUX2 stages (non-inverting) |
| 45 | NAND2 plus 10 XNOR2 stages used as inverters |
| 46 | 11-stage A22OI ring (used as inverters) |
| 47 | NAND2 plus 5 AND2 stages (non-inverting) |
| 48 | slow reference ring (41 stages) |
| 49 | NAND2 plus 10 inverters, every one the library cell `inv_1` (smallest drive) |
| 50 | NAND2 plus 10 inverters, every one `inv_4` |
| 51 | NAND2 plus 10 inverters, every one `inv_8` |
| 52 to 59 | off (count stays 0) |
| 60 | delay-line view of ring 0 (11-stage inverter ring) |
| 61 | delay-line view of ring 17 (5-stage inverter ring) |
| 62 | delay-line view of ring 18 (21-stage inverter ring) |
| 63 | delay-line view of loop 26 (Kogge-Stone 8) |

Loops 23 to 26 hold one operand input of the adder at the loop signal and the others at constants (b = 0, carry-in = 1, other bits 1), so the signal runs through the whole carry structure. A NAND gate with the enable feeds the carry out back to the input: one inversion, so the loop oscillates at about twice the carry delay. Loops 21 and 22 start at the carry-in instead. All adders are complete adders (sum and carry out) and are checked exhaustively in simulation.

**Delay-line view (slots 60 to 63).** In these slots the selected oscillator also feeds a chain of 24 inverters. Every tap is sampled once on a clock edge during the clear phase of each measurement (about 7 clock cycles after `gate_start`) and held. After `gate_done`, read the 24-bit snapshot from `uo_out` as three bytes, selected by `{div_sel, byte_sel}` = 0 (taps 0 to 7), 1 (taps 8 to 15) and 2 (taps 16 to 23). The pattern of transitions shows the oscillator period and phase in units of one inverter delay. The sampling clock is not locked to the oscillator, so each snapshot catches a random phase: repeat the measurement hundreds of times and use the spread of the transition spacing as a period-jitter estimate. A snapshot can be wrong at one tap if a transition arrives right at the sampling edge. In these slots the count is not readable (the same oscillators can be counted in slots 0, 17, 18 and 26). Outside slots 60 to 63 the chain is held still.

**Heater.** With `heat_en` = 1, 20 extra free-running inverter rings run and dissipate power. It warms the die locally, so nearby ring frequencies fall. How much it warms is not known before measurement.

**Aging pair.** Ring A runs whenever `ring_en` or `stress_en` is 1. Ring B runs only when `ring_en` is 1. Leave `stress_en` high for days, measure both rings with `ring_en` = 1, and compare their frequencies over time.

**Entropy bit.** `trng_bit` (`uio[6]`) captures the XOR of the raw outputs of rings 0 to 4 on each rising edge of `div_out`. Record it on every rising edge of `div_out` (use `div_sel` = 3 for a slow tap). Do not run the heater during entropy tests. Randomness is not known before measurement and needs standard randomness tests.

All gates are wrapped so synthesis cannot merge or simplify them. This is a pre-silicon design: no chip measurements exist yet.

## Expected frequency (simulation only)

These numbers come from ngspice on the IHP SG13CMOS5L cell models, for the 11-stage inverter ring (NAND2 enable and 10 inverters) loaded by the first divider flop. Wiring and placement capacitance are not included, so the chip will run slower. They are simulation, not chip measurements. The other loops have no transistor-level simulation yet.

| Corner | -40 C | 27 C | 125 C |
|---|---|---|---|
| tt | 1.874 GHz | 1.844 GHz | 1.790 GHz |
| ss | 1.559 GHz | 1.519 GHz | 1.472 GHz |
| ff | 2.292 GHz | 2.254 GHz | 2.175 GHz |

At the /64 tap the expected count for this ring is about 30,000 (ss, 125 C) to 47,000 (ff, -40 C), inside the 16-bit counter limit of 65,535. The typical (tt, 27 C) count is about 37,800.

## How to test

1. Reset with `rst_n` low, then high. Set `osc_sel` on `ui[7:5]`, `uio[3:2]` and `uio[7]`, set `ring_en` = 1, and pick `div_sel`.
2. Pulse `gate_start` (`ui[0]`) high then low. About 1.4 ms later `gate_done` (`uio[0]`) goes high.
3. Read `uo_out` with `byte_sel` = 0 (low byte), then with `byte_sel` = 1 (high byte). Count = high x 256 + low.
4. Repeat for each oscillator, and at different temperatures and supply voltages.

Pins: `heat_en` is `uio[4]`, `stress_en` is `uio[5]`, `trng_bit` is `uio[6]`.

## External hardware

None needed. A microcontroller (for example the RP2040 on the Tiny Tapeout demo board) can drive the pins and read the count.
