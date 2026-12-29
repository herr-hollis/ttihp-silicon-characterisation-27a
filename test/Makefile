# Runs the RTL tests:            make
# With the real gate lengths:    make FULL=yes   (slow)
# The demo for GTKWave:          make SHOW=yes   then: gtkwave tb.vcd showcase.gtkw
# Netlist of the finished chip:  make GATES=yes  (needs gate_level_netlist.v, the GitHub job gl_test puts it here)
SIM ?= icarus
TOPLEVEL_LANG ?= verilog
FULL ?= no
export FULL
SRC_DIR = $(PWD)/../src
PROJECT_SOURCES = project.v cells.v rings.v adders.v si_core.v
ifeq ($(GATES),yes)
SIM_BUILD = sim_build/gl
VERILOG_SOURCES += $(PWD)/gate_level_netlist.v $(PWD)/gl_cells.v $(PWD)/tb_gl.v
COCOTB_TEST_MODULES = test_gl
else
VERILOG_SOURCES += $(addprefix $(SRC_DIR)/,$(PROJECT_SOURCES)) $(PWD)/tb.v
COMPILE_ARGS += -DCOCOTB_SIM=1 -I$(SRC_DIR)
ifeq ($(FULL),yes)
SIM_BUILD = sim_build/full
COMPILE_ARGS += -DFULL_LENGTH=1
endif
COCOTB_TEST_MODULES = test
ifeq ($(SHOW),yes)
SIM_BUILD = sim_build/show
COMPILE_ARGS += -DSHOW=1
COCOTB_TEST_MODULES = showcase
endif
endif
TOPLEVEL = tb
include $(shell cocotb-config --makefiles)/Makefile.sim
