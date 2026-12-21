<!---
This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections. You can also include images in this folder and reference them in the markdown.
-->

## How it works

The chip measures how fast simple logic runs in silicon. It holds a bank of 23 ring-style oscillators and loops built from adders. Only one is measured at a time, chosen by `osc_sel`. The selected oscillator drives a 12-stage divide-by-2 chain and a 16-bit counter. A gate window of 65,536 clock cycles (1.31 ms at 50 MHz) is opened by `gate_start`. When it closes, the count is read from `uo_out`.

The oscillator frequency is `count x divider / (65,536 / f_clk)`. With the /64 tap, divider = 64.

| osc_sel | Oscillator |
|---|---|
| 0 | 11-stage inverter ring (reference) |
| 1 to 16 | 16 identical 11-stage inverter rings (mismatch array: differences show random variation across the die) |
| 17 | 5-stage inverter ring |
| 18 | 21-stage inverter ring (rings 17, 0 and 18 give the delay per stage from the frequency versus stage count) |
| 19 | 11-stage NAND2 ring |
| 20 | 11-stage NOR2 ring |
| 21 | 8-bit ripple-carry adder carry path in a loop |
| 22 | 8-bit carry-select adder carry path in a loop |
| 23 to 31 | off (count stays 0) |

Each adder loop holds `a = 11111111` and `b = 0`, so a carry at the input runs through every bit. A NAND gate feeds the carry out back to the carry in, and the loop oscillates at about twice the carry delay.

`jit_bit` (`uio[6]`) captures oscillator 0 on each rising edge of `div_out`. With another oscillator selected, this gives a bit stream whose randomness comes from timing jitter between two free-running oscillators.

All gates are wrapped so synthesis cannot merge or simplify them. This is a pre-silicon design: no chip measurements exist yet.

## How to test

1. Reset with `rst_n` low, then high. Set `osc_sel` on `ui[7:5]` and `uio[3:2]`, set `ring_en` = 1, and pick `div_sel`.
2. Pulse `gate_start` (`ui[0]`) high then low. About 1.4 ms later `gate_done` (`uio[0]`) goes high.
3. Read `uo_out` with `byte_sel` = 0 (low byte), then with `byte_sel` = 1 (high byte). Count = high x 256 + low.
4. Repeat for each oscillator, and at different temperatures and supply voltages.

For `jit_bit`, record `jit_bit` on every rising edge of `div_out` (use `div_sel` = 3 for a slow tap).

## External hardware

None needed. A microcontroller (for example the RP2040 on the Tiny Tapeout demo board) can drive the pins and read the count.
