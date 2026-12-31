# Clocks for the final timing check after layout. Only that check reads this file (SIGNOFF_SDC_FILE in
# config.json). The layout tools never see it, so it cannot change the layout.
#
# The standard constraints know one clock, clk. The other 65 registers of this chip run on the write
# strobe, on clk / 2 and on the rings. Without this file the check skips them and the build page says
# "There are 65 unclocked register/latch pins".

source $::env(SCRIPTS_DIR)/base.sdc

# 1. uio_in[5] writes the registers. Address and data must hold still from 25 ns before the pulse until
#    25 ns after it.
create_clock -name wr -period 100 [get_ports {uio_in[5]}]
unset_input_delay -clock [get_clocks clk] [get_ports {uio_in[5]}]
set_input_delay 75 -clock [get_clocks wr] -add_delay [get_ports {ui_in[*] uio_in[2] uio_in[3] uio_in[4]}]

# 2. clk / 2 runs the path test.
create_generated_clock -name c2 -source [get_ports clk] -master_clock [get_clocks clk] -divide_by 2 \
    [get_pins -of_objects [get_nets core.c2] -filter "direction==output"]
#    The delay line is the path under test. With many steps it is too slow on purpose, so it is not checked.
set_false_path -through [get_nets core.line_out]
#    The register "late" is clocked four delay steps after the edge that changes the warning, not one cycle later.
set_multicycle_path 0 -setup \
    -to [get_pins -of_objects [get_cells -of_objects [get_nets core.u_path.late]] -filter "lib_pin_name==D"]

# 3. The selected ring runs the counter. The period is a little shorter than that of the fastest ring (64) in the
#    transistor-level simulation of the same corner: 0.75, 0.47 and 0.31 ns (sim/supply_sim.py).
set period 0.70
if { [info exists ::env(_CURRENT_CORNER_NAME)] } {
    switch -glob $::env(_CURRENT_CORNER_NAME) {
        *_typ_*  { set period 0.45 }
        *_fast_* { set period 0.30 }
    }
}
set osc [get_pins -of_objects [get_nets core.osc] -filter "direction==output"]
create_clock -name ring -period $period $osc
create_generated_clock -name ring_2 -source $osc -master_clock [get_clocks ring] -divide_by 2 \
    [get_pins -of_objects [get_nets core.q0] -filter "direction==output"]
#    Every further stage of the counter is clocked by the stage before it. All are checked at the speed of the first.
create_clock -name ring_4 -period [expr 4 * $period] \
    [get_pins -of_objects [get_nets core.cnt_n*] -filter "lib_pin_name==CLK"]

set_propagated_clock [all_clocks]

# The strobe, clk and the rings have no fixed relation. Signals between them pass through two registers or are only
# used while they hold still.
set_clock_groups -asynchronous -group [get_clocks {clk c2}] -group [get_clocks wr] -group [get_clocks {ring ring_2 ring_4}]
