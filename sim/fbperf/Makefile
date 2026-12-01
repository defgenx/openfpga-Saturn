# Frame bench: a VDP1 command list from a full-system VRAM dump through VDP1P and the Pocket memories (tb_fbperf.sv).
#   make -C sim/fbperf VRAM=<dump> [LISTS=n]
ROOT := ../..
M    := $(ROOT)/src/fpga/core/mem
V1   := $(ROOT)/src/fpga/saturn/Saturn/VDP1P
SRC  := $(V1)/VDP1P_pkg.sv $(V1)/VDP1P.sv $(M)/vdp1_fb_pocket.sv $(M)/sram_pocket.sv $(M)/ddram_pocket.sv $(M)/psram_sync.sv \
        ../mem/models/psram_bench.sv ../mem/models/psram_model.sv ../mem/models/sram_model.sv ../sys/models/altera_mf_sim.sv
B    ?= obj
LISTS ?= 4
VFLAGS := --binary --timing -j 8 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-PROCASSWIRE -Wno-BLKANDNBLK -Wno-MULTIDRIVEN \
          --x-assign 0 --x-initial 0 -O3 -CFLAGS -O2 --top-module tb_fbperf -f ../sys/macros_qsf.f $(VEXTRA)

$(B)/Vtb_fbperf: tb_fbperf.sv $(SRC) Makefile
	verilator $(VFLAGS) -Mdir $(B) $(SRC) tb_fbperf.sv > $(B).log 2>&1 || (tail -30 $(B).log; false)

run: $(B)/Vtb_fbperf
	./$(B)/Vtb_fbperf +VRAM=$(VRAM) +LISTS=$(LISTS)
.PHONY: run
