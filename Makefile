# ============================================================
# Makefile — RV32I Pipelined Core (Verilator 5+)
# ============================================================
VERILATOR  = verilator
PYTHON     ?= python3
TOP_MODULE ?= tb_core
BUILD_DIR  = obj_dir
SIM_BIN    = $(BUILD_DIR)/V$(TOP_MODULE)

PROGRAM    ?= tb/programs/sample_hazards.s
MAX_CYCLES ?= 100000
SIM_ARGS   ?=
# Phase 3 configuration (run 'make clean' after changing these)
IC_SETS ?= 16
IC_WAYS ?= 2
DC_SETS ?= 16
DC_WAYS ?= 2
TLB_ENTRIES ?= 8
TRAP_VECTOR ?= 0x100

# List rv32i_pkg.sv first so all modules see shared types
RTL_SRCS = rtl/rv32i_pkg.sv \
           rtl/regfile.sv \
           rtl/alu.sv \
           rtl/imem.sv \
           rtl/dmem.sv \
           rtl/if_stage.sv \
           rtl/id_stage.sv \
           rtl/ex_stage.sv \
           rtl/mem_stage.sv \
           rtl/wb_stage.sv \
           rtl/hazard_unit.sv \
           rtl/branch_predictor.sv \
           rtl/cache.sv \
           rtl/tlb.sv \
           rtl/core_top.sv

TB_SRCS  = tb/tb_core.sv

# Verilator 5 flags
VFLAGS = --binary --timing --trace --assert -Wall \
         --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
         --top-module $(TOP_MODULE) \
         -GIC_SETS=$(IC_SETS) -GIC_WAYS=$(IC_WAYS) \
         -GDC_SETS=$(DC_SETS) -GDC_WAYS=$(DC_WAYS) \
         -GTLB_ENTRIES=$(TLB_ENTRIES) \
         --Mdir $(BUILD_DIR)

.PHONY: all build test assemble clean cov

all: test

build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS)

test: build
	$(PYTHON) sw/run_test.py $(PROGRAM) --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) --trap-vector $(TRAP_VECTOR) $(SIM_ARGS)

# Bonus: run every program in all modes and merge functional coverage
cov:
	$(VERILATOR) $(filter-out --binary,$(VFLAGS)) --cc --exe --build --coverage-user \
		--Mdir obj_dir_cov $(RTL_SRCS) $(TB_SRCS) $(abspath tb/cov_main.cpp) -o V$(TOP_MODULE)
	$(PYTHON) sw/coverage.py --sim obj_dir_cov/V$(TOP_MODULE) --trap-vector $(TRAP_VECTOR)

assemble:
	$(PYTHON) sw/asm.py $(PROGRAM)

clean:
	rm -rf $(BUILD_DIR) obj_dir_cov coverage_out *.vcd retire_log.txt golden_log.txt
