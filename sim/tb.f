// -----------------------------------------------------------------------------
//  tb.f - UVM testbench files, in compile order (packages before users)
//  Paths use $SPI_ROOT (project root), set by sim/Makefile and sim/run.csh.
// -----------------------------------------------------------------------------

// include directories for `include inside the packages
+incdir+${SPI_ROOT}/vip/apb_vip
+incdir+${SPI_ROOT}/vip/spi_vip
+incdir+${SPI_ROOT}/regmodel
+incdir+${SPI_ROOT}/tb
+incdir+${SPI_ROOT}/sequences
+incdir+${SPI_ROOT}/testcases

// VIPs (uncomment when written)
// ${SPI_ROOT}/vip/apb_vip/apb_if.sv
// ${SPI_ROOT}/vip/apb_vip/apb_pkg.sv
${SPI_ROOT}/vip/spi_vip/spi_if.sv
${SPI_ROOT}/vip/spi_vip/spi_pkg.sv

// register model (uncomment when written)
// ${SPI_ROOT}/regmodel/spi_reg_pkg.sv

// environment
${SPI_ROOT}/tb/spi_env_pkg.sv

// sequences (uncomment when written)
// ${SPI_ROOT}/sequences/spi_seq_pkg.sv

// tests
${SPI_ROOT}/testcases/spi_test_pkg.sv

// top module
${SPI_ROOT}/tb/testbench.sv
