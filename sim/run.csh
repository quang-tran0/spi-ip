#!/bin/csh -f
# =============================================================================
#  SPI IP - run unit tests with Synopsys VCS (csh / tcsh)
#
#    ./run.csh spi_fifo                 compile + run tb/unit/tb_spi_fifo.sv
#    ./run.csh spi_shift -seed 7        run with another random seed
#    ./run.csh spi_shift -verdi         run, then open Verdi
#    ./run.csh -regress                 run every unit test, print a summary
#    ./run.csh -uvm spi_sanity_test     compile + run one UVM test (compile.f)
#    ./run.csh -uvm spi_sanity_test -seed 3 -verdi
#    ./run.csh -clean                   remove sim/out
#
#  Every unit test compiles all files in rtl/ and uses tb_<unit> as top.
#  Output goes to sim/out/<unit>/ (compile.log, sim.log, waves.fsdb).
# =============================================================================

# Ignore the user's ~/.cshrc settings when started as "csh run.csh" (without -f):
# aliases such as "cd -> cd; ls" and "set time" would break the commands below.
unalias cd chdir pwd ls rm mkdir grep tail vcs verdi
unset time

# ---------------------------------------------------------------- paths ------
set sim_dir = `dirname $0`
set sim_dir = `chdir $sim_dir && pwd`
set root    = `chdir $sim_dir/.. && pwd`
set self    = $sim_dir/run.csh

# ------------------------------------------------------------- arguments -----
set unit    = ""
set seed    = 1
set verdi   = 0
set regress = 0
set clean   = 0
set uvm_test = ""

while ($#argv > 0)
  switch ("$argv[1]")
    case -uvm:
      shift
      if ($#argv == 0) goto usage
      set uvm_test = $argv[1]
      breaksw
    case -seed:
      shift
      if ($#argv == 0) goto usage
      set seed = $argv[1]
      breaksw
    case -verdi:
      set verdi = 1
      breaksw
    case -regress:
      set regress = 1
      breaksw
    case -clean:
      set clean = 1
      breaksw
    case -h:
    case -help:
      goto usage
    case -*:
      echo "Unknown option: $argv[1]"
      goto usage
    default:
      set unit = $argv[1]
      breaksw
  endsw
  shift
end

# ----------------------------------------------------------------- clean -----
if ($clean) then
  rm -rf $sim_dir/out
  echo "Removed $sim_dir/out"
  exit 0
endif

# --------------------------------------------------------------- regress -----
if ($regress) then
  set units = (spi_fifo spi_baud spi_shift spi_top)
  set fail  = 0
  foreach u ($units)
    # each run's console output goes to out/<unit>/run.log; the result is read
    # from that log, not from the exit status
    mkdir -p $sim_dir/out/$u
    set log = $sim_dir/out/$u/run.log
    csh -f $self $u -seed $seed >& $log
    grep -q "==> $u: PASSED" $log
    if ($status == 0) then
      echo "PASS  $u"
    else
      echo "FAIL  $u   (sim/out/$u/run.log):"
      tail -3 $log | sed 's/^/        /'
      set fail = 1
    endif
  end
  exit $fail
endif

# -------------------------------------------------------------------- UVM -----
if ("$uvm_test" != "") then
  setenv SPI_ROOT $root                     # used inside rtl.f / tb.f / compile.f
  set uvm_out  = $sim_dir/out/uvm
  set test_out = $uvm_out/$uvm_test
  mkdir -p $test_out

  set fsdb_opts = ""
  if ($?VERDI_HOME) set fsdb_opts = "+define+FSDB"

  chdir $uvm_out
  vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps -kdb -debug_access+all \
      -top testbench -o simv -l compile.log $fsdb_opts \
      -f $sim_dir/compile.f
  if ($status != 0) then
    echo "==> $uvm_test: COMPILE FAILED (see $uvm_out/compile.log)"
    exit 1
  endif

  chdir $test_out
  rm -f sim.log
  $uvm_out/simv +UVM_TESTNAME=$uvm_test +UVM_VERBOSITY=UVM_MEDIUM \
                +ntb_random_seed=$seed -l sim.log
  grep -q "TEST PASSED" sim.log
  if ($status == 0) then
    echo "==> $uvm_test: PASSED (seed $seed)"
    set rc = 0
  else
    echo "==> $uvm_test: FAILED (see $test_out/sim.log)"
    set rc = 1
  endif

  if ($verdi && -f waves.fsdb) verdi -dbdir $uvm_out/simv.daidir -ssf waves.fsdb &
  exit $rc
endif

# -------------------------------------------------------------- one unit -----
if ("$unit" == "") goto usage

set top = tb_$unit
set tb  = $root/tb/unit/$top.sv
set out = $sim_dir/out/$unit

if (! -f $tb) then
  echo "Testbench not found: $tb"
  exit 1
endif
mkdir -p $out
rm -f $out/sim.log          # never report a stale result

# FSDB dumping, only when VERDI_HOME is set. With -kdb and VERDI_HOME, VCS links
# the FSDB dumper by itself (no -P novas.tab / pli.a needed).
set fsdb_opts = ""
if ($?VERDI_HOME) then
  set fsdb_opts = "+define+FSDB"
endif

chdir $out

# compile ($fsdb_opts is left unquoted on purpose: it splits into options)
vcs -full64 -sverilog -timescale=1ns/1ps -kdb -debug_access+all \
    -top $top -o simv -l compile.log \
    $fsdb_opts $root/rtl/*.sv $tb
if ($status != 0) then
  echo "==> $unit: COMPILE FAILED (see $out/compile.log)"
  exit 1
endif

# run
./simv +ntb_random_seed=$seed -l sim.log
grep -q "TEST PASSED" sim.log
if ($status == 0) then
  echo "==> $unit: PASSED (seed $seed)"
  set rc = 0
else
  echo "==> $unit: FAILED (see $out/sim.log)"
  set rc = 1
endif

if ($verdi) then
  if (-f waves.fsdb) then
    # restore the signal list saved from nWave (File > Save Signal), if any
    set rc_file = $sim_dir/wave_$unit.rc
    if (-f $rc_file) then
      verdi -dbdir simv.daidir -ssf waves.fsdb -sswr $rc_file &
    else
      verdi -dbdir simv.daidir -ssf waves.fsdb &
    endif
  else
    echo "No waves.fsdb (is VERDI_HOME set?)"
  endif
endif

exit $rc

# ----------------------------------------------------------------- usage -----
usage:
  echo "Usage: run.csh <unit> [-seed N] [-verdi]"
  echo "       run.csh -regress [-seed N]"
  echo "       run.csh -uvm <test> [-seed N] [-verdi]"
  echo "       run.csh -clean"
  echo "Units: spi_fifo spi_baud spi_shift spi_top"
  exit 1
