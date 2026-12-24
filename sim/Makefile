# =============================================================================
#  SPI IP - unit test Makefile (Synopsys VCS + Verdi)
#
#    make unit UNIT=spi_fifo        compile + run tb/unit/tb_spi_fifo.sv
#    make unit UNIT=spi_shift SEED=7
#    make regress                   run every unit test, print a summary
#    make verdi UNIT=spi_shift      open the last run in Verdi
#    make clean
#
#  Every unit test compiles all files in rtl/ and selects tb_<UNIT> as top.
#  Output goes to sim/out/<UNIT>/ (git-ignored).
#
#  UVM environment (files listed in sim/compile.f):
#    make uvm TEST=spi_sanity_test  compile + run one UVM test
#    make uvm_compile               compile only (sim/out/uvm/)
#    make uvm_run TEST=... SEED=3   run again without compiling
#    make uvm_verdi TEST=...        open that test's waves in Verdi
# =============================================================================

VCS    ?= vcs -full64
VERDI  ?= verdi
UNIT   ?= spi_fifo
SEED   ?= 1
PARAMS ?=
UNITS  := spi_fifo spi_baud spi_shift spi_top

ROOT := $(abspath ..)
OUT  := $(abspath out/$(UNIT))
TOP  := tb_$(UNIT)
RTL  := $(wildcard $(ROOT)/rtl/*.sv)
TB   := $(ROOT)/tb/unit/$(TOP).sv

VCS_OPTS := -sverilog -timescale=1ns/1ps -kdb -debug_access+all \
            -top $(TOP) -o $(OUT)/simv -Mdir=$(OUT)/csrc -l $(OUT)/compile.log

# FSDB dumping for Verdi when VERDI_HOME is set (VCS links the dumper by itself
# with -kdb and VERDI_HOME; no -P novas.tab / pli.a needed)
ifdef VERDI_HOME
  VCS_OPTS += +define+FSDB
endif

.PHONY: unit compile run regress verdi clean

unit: compile run

compile:
	@mkdir -p $(OUT)
	cd $(OUT) && $(VCS) $(VCS_OPTS) $(PARAMS) $(RTL) $(TB)

run:
	cd $(OUT) && ./simv +ntb_random_seed=$(SEED) -l $(OUT)/sim.log
	@grep -q "TEST PASSED" $(OUT)/sim.log && echo "==> $(UNIT): PASSED" \
	  || (echo "==> $(UNIT): FAILED (see $(OUT)/sim.log)"; exit 1)

regress:
	@fail=0; for u in $(UNITS); do \
	  $(MAKE) --no-print-directory unit UNIT=$$u SEED=$(SEED) > /dev/null 2>&1 \
	    && echo "PASS  $$u" || { echo "FAIL  $$u  (sim/out/$$u/)"; fail=1; }; \
	done; exit $$fail

# Opens the design database and the FSDB. If sim/wave_<UNIT>.rc exists (saved
# from nWave with File > Save Signal), its signals are restored automatically.
WAVE_RC := $(abspath wave_$(UNIT).rc)

verdi:
	@test -f $(OUT)/waves.fsdb || { echo "No $(OUT)/waves.fsdb: run 'make unit UNIT=$(UNIT)' with VERDI_HOME set"; exit 1; }
	cd $(OUT) && $(VERDI) -dbdir $(OUT)/simv.daidir -ssf $(OUT)/waves.fsdb \
	  $(if $(wildcard $(WAVE_RC)),-sswr $(WAVE_RC)) &

# ----------------------------------------------------------------- UVM ---
# used inside rtl.f / tb.f / compile.f (no comment on the same line: make
# would keep the spaces before it as part of the value)
export SPI_ROOT := $(ROOT)

TEST     ?= spi_sanity_test
UVM_VERB ?= UVM_MEDIUM
UVM_OUT  := $(abspath out/uvm)
TEST_OUT := $(UVM_OUT)/$(TEST)

UVM_OPTS := -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps -kdb -debug_access+all \
            -top testbench -o $(UVM_OUT)/simv -Mdir=$(UVM_OUT)/csrc \
            -l $(UVM_OUT)/compile.log -f $(ROOT)/sim/compile.f
ifdef VERDI_HOME
  UVM_OPTS += +define+FSDB
endif

.PHONY: uvm uvm_compile uvm_run uvm_verdi

uvm: uvm_compile uvm_run

uvm_compile:
	@mkdir -p $(UVM_OUT)
	cd $(UVM_OUT) && $(VCS) $(UVM_OPTS) $(PARAMS)

uvm_run:
	@mkdir -p $(TEST_OUT)
	cd $(TEST_OUT) && $(UVM_OUT)/simv +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(UVM_VERB) \
	  +ntb_random_seed=$(SEED) -l $(TEST_OUT)/sim.log
	@grep -q "TEST PASSED" $(TEST_OUT)/sim.log && echo "==> $(TEST): PASSED" \
	  || (echo "==> $(TEST): FAILED (see $(TEST_OUT)/sim.log)"; exit 1)

uvm_verdi:
	@test -f $(TEST_OUT)/waves.fsdb || { echo "No $(TEST_OUT)/waves.fsdb: run 'make uvm TEST=$(TEST)' with VERDI_HOME set"; exit 1; }
	cd $(TEST_OUT) && $(VERDI) -dbdir $(UVM_OUT)/simv.daidir -ssf $(TEST_OUT)/waves.fsdb &

clean:
	rm -rf out
