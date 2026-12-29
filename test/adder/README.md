Exhaustive check of the adders that are used in the oscillator loops:

    iverilog -g2012 -DCOCOTB_SIM=1 -s tb_adders -s tb -o tb_adders ../../src/cells.v ../../src/adders.v tb_adders.v
    vvp tb_adders
