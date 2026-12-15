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

# FSDB dumping for Verdi when VERDI_HOME is set
ifdef VERDI_HOME
  VCS_OPTS += +define+FSDB \
              -P $(VERDI_HOME)/share/PLI/VCS/LINUX64/novas.tab \
                 $(VERDI_HOME)/share/PLI/VCS/LINUX64/pli.a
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

verdi:
	cd $(OUT) && $(VERDI) -dbdir $(OUT)/simv.daidir -ssf $(OUT)/waves.fsdb &

clean:
	rm -rf out
