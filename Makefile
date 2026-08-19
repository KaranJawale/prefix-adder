# Copyright (c) 2026. Licensed under the Apache License, Version 2.0.
# SPDX-License-Identifier: Apache-2.0
#
# Build/simulation flow for the prefix adder project (Verilator).
#
# Assertions are enabled (--assert) on every simulation target so the in-RTL
# assertions and the testbench assertions are actually evaluated. Verilator does
# NOT evaluate SystemVerilog assertions unless --assert is passed.

VERILATOR ?= verilator

# Common flags.
LINT_FLAGS  := --lint-only -Wall --timescale 1ns/1ps
SIM_FLAGS   := --binary -Wall --assert --timing --timescale 1ns/1ps
RTL         := rtl/prefix_black_cell.sv rtl/prefix_adder.sv

# Default width for the top-level adder simulation.
N ?= 32
# Random vectors for the large-N campaign.
RVEC ?= 200000

.PHONY: all lint sim-cell sim-adder sim-adder-exhaustive sim-all clean

all: lint sim-all

# Ensure the simulation output directory exists (a fresh checkout has no sim/).
sim:
	mkdir -p sim

# ---------------------------------------------------------------------------
# Lint: full RTL, -Wall, must be clean.
# ---------------------------------------------------------------------------
lint:
	$(VERILATOR) $(LINT_FLAGS) -f flist.f --top-module prefix_adder

# ---------------------------------------------------------------------------
# Unit test: exhaustive black-cell (all 16 input combinations).
# ---------------------------------------------------------------------------
sim-cell: | sim
	$(VERILATOR) $(SIM_FLAGS) rtl/prefix_black_cell.sv tb/tb_prefix_black_cell.sv \
		--top-module tb_prefix_black_cell -o sim_cell --Mdir sim/obj_cell
	./sim/obj_cell/sim_cell

# ---------------------------------------------------------------------------
# Top-level adder at width N (directed corners + random for N>8).
#   make sim-adder            (N=32)
#   make sim-adder N=64
# ---------------------------------------------------------------------------
sim-adder: | sim
	$(VERILATOR) $(SIM_FLAGS) $(RTL) tb/tb_prefix_adder.sv \
		--top-module tb_prefix_adder -GTN=$(N) -GRANDOM_VECTORS=$(RVEC) \
		-o sim_adder_$(N) --Mdir sim/obj_adder_$(N)
	./sim/obj_adder_$(N)/sim_adder_$(N)

# ---------------------------------------------------------------------------
# Exhaustive small-N proofs (every input combination).
# ---------------------------------------------------------------------------
sim-adder-exhaustive: | sim
	$(VERILATOR) $(SIM_FLAGS) $(RTL) tb/tb_prefix_adder.sv \
		--top-module tb_prefix_adder -GTN=4 -o sim_adder_4 --Mdir sim/obj_adder_4
	./sim/obj_adder_4/sim_adder_4
	$(VERILATOR) $(SIM_FLAGS) $(RTL) tb/tb_prefix_adder.sv \
		--top-module tb_prefix_adder -GTN=8 -o sim_adder_8 --Mdir sim/obj_adder_8
	./sim/obj_adder_8/sim_adder_8

# ---------------------------------------------------------------------------
# Everything.
# ---------------------------------------------------------------------------
sim-all: sim-cell sim-adder-exhaustive sim-adder

clean:
	rm -rf sim/obj_* sim/o*
