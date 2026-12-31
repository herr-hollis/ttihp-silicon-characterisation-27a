# Tests

RTL simulation of the complete chip with [cocotb](https://docs.cocotb.org/en/stable/) and Icarus Verilog.

    pip install -r requirements.txt
    make                # all tests, about 10 to 15 minutes
    make FULL=yes       # with the real measurement length of 65,536 clock cycles (hours)
    make SHOW=yes       # only the demo, for the wave viewer (under a minute)

After layout, the GitHub job `gl_test` runs `make GATES=yes`. It tests the netlist of the finished chip: all 92 oscillators, the counter with its full length, every delay step, the path test, the reflex and the link (`test_gl.py`, about 15 seconds). The cells in `gl_cells.v` carry typical library delays, because the models that come with the library have no delay and a ring without delay stops the simulator. Rising and falling edges have their own delay, and the flip-flops ignore clock pulses that are too short. So the test fails if the pulses of a ring get lost on the way to the counter.

One test only: `COCOTB_TEST_FILTER=test_path_and_reflex make`

## The demo in GTKWave

    make SHOW=yes
    gtkwave tb.vcd showcase.gtkw

The top row `act` names what is shown:

| act | What to look at |
|---|---|
| `DROOP` | `supply_mV` falls each time `crowd_on` goes high |
| `IN TIME` | a signal through 49 delay steps meets its deadline, `late` stays 0 |
| `LATE` | the crowd runs, the supply droops, `late` goes to 1 |
| `RESCUED` | `rescue` is switched on and `late` returns to 0 |
| `APART` | eight rings that started together drift apart. Click here and press zoom in (+) about nine times |
| `IN STEP` | with `link` on, the same eight rings stay together. Zoom in the same way |

## The tests

`tb.v` holds a simple supply model. It turns the number of running rings into a supply dip and makes every gate in `../src/cells.v` slower. The gate delays and the supply values are assumptions for testing the logic and the measurement method.

| Test | What it proves |
|---|---|
| `test_id_and_reset_state` | the ID can be read, nothing runs after reset |
| `test_every_ring_alone` | each slot starts exactly one ring, and its count gives the right frequency |
| `test_empty_slots_are_quiet` | unused slots run nothing |
| `test_crowd_size` | the crowd grows in steps of 8 rings, the heavy rings have their own switch |
| `test_crowd_slows_the_ring` | the count follows the supply dip |
| `test_scope_window` | the scope reads the average speed inside one clock cycle |
| `test_delay_line_steps` | the delay line measures its own steps |
| `test_path_and_reflex` | late edges are found, the crowd causes them, the reflex removes them |
| `test_capture_clock_is_clean` | the capture clock has no extra edges while the reflex switches |
| `test_link_pulls_rings_into_step` | eight rings with eight speeds run at one speed when they are linked |
| `test_free_mode` | the divided outputs for sound and frequency counters |
| `test_restart_and_reset` | restart during a measurement, reset at any time |
| `test_board_script` | the script for the real demo board drives the simulated chip |

`adder/` holds an exhaustive check of the adders.
