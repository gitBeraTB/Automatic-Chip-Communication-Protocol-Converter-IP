# =============================================================================
# Makefile – Automatic Chip Communication Protocol Converter IP
# Simulator: Icarus Verilog + Python Cocotb
#
# Usage:
#   make sim_axi4_to_ahb    (runs AXI4→AHB tests)
#   make sim_axi4_to_apb    (runs AXI4→APB tests)
#   make sim_axi4_to_spi    (runs AXI4→SPI tests)
#   make all                (runs all test suites sequentially)
#   make clean
# =============================================================================

SIM      ?= icarus
TOPLEVEL ?= protocol_converter_top

# RTL source list (order matters for package dependency)
VERILOG_SOURCES := \
    $(PWD)/rtl/protocol_pkg.sv           \
    $(PWD)/rtl/protocol_detector.sv      \
    $(PWD)/rtl/transaction_buffer.sv     \
    $(PWD)/rtl/axi4_slave_bridge.sv      \
    $(PWD)/rtl/ahb_slave_bridge.sv       \
    $(PWD)/rtl/apb_slave_bridge.sv       \
    $(PWD)/rtl/axi4_master_bridge.sv     \
    $(PWD)/rtl/ahb_master_bridge.sv      \
    $(PWD)/rtl/apb_master_bridge.sv      \
    $(PWD)/rtl/spi_master_bridge.sv      \
    $(PWD)/rtl/i2c_master_bridge.sv      \
    $(PWD)/rtl/uart_bridge.sv            \
    $(PWD)/rtl/protocol_converter_top.sv

# Icarus Verilog compile flags
COMPILE_ARGS += -g2012

# Python path – makes tb/ importable as a package AND makes sub-packages
# (uvm_base, agents, sequences) directly importable from test files.
export PYTHONPATH := $(PWD):$(PWD)/tb:$(PYTHONPATH)

# Waveform
WAVES ?= 1
ifeq ($(WAVES),1)
COMPILE_ARGS += -DWAVES
endif

# ---------------------------------------------------------------------------
# Per-suite targets – each invokes cocotb via its own sub-make to avoid
# circular dependency with the cocotb-included Makefile.sim 'sim' target.
# ---------------------------------------------------------------------------
.PHONY: all sim_axi4_to_ahb sim_axi4_to_apb sim_axi4_to_spi clean setup results

all: sim_axi4_to_ahb sim_axi4_to_apb sim_axi4_to_spi

sim_axi4_to_ahb:
	$(MAKE) -f $(PWD)/Makefile.cocotb \
	    MODULE=tb.test_axi4_to_ahb \
	    COCOTB_RESULTS_FILE=sim/results_axi4_ahb.xml \
	    SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) \
	    VERILOG_SOURCES="$(VERILOG_SOURCES)" \
	    COMPILE_ARGS="$(COMPILE_ARGS)"

sim_axi4_to_apb:
	$(MAKE) -f $(PWD)/Makefile.cocotb \
	    MODULE=tb.test_axi4_to_apb \
	    COCOTB_RESULTS_FILE=sim/results_axi4_apb.xml \
	    SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) \
	    VERILOG_SOURCES="$(VERILOG_SOURCES)" \
	    COMPILE_ARGS="$(COMPILE_ARGS)"

sim_axi4_to_spi:
	$(MAKE) -f $(PWD)/Makefile.cocotb \
	    MODULE=tb.test_axi4_to_spi \
	    COCOTB_RESULTS_FILE=sim/results_axi4_spi.xml \
	    SIM=$(SIM) TOPLEVEL=$(TOPLEVEL) \
	    VERILOG_SOURCES="$(VERILOG_SOURCES)" \
	    COMPILE_ARGS="$(COMPILE_ARGS)"

setup:
	pip install -r requirements.txt

results:
	@echo "=== Test Results ==="
	@for f in sim/results_*.xml; do \
	    echo "--- $$f ---"; \
	    grep -E "(tests|failures|errors)" $$f || true; \
	done

clean::
	rm -rf sim_build __pycache__ sim/*.vcd sim/*.xml *.vvp
	find . -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true
