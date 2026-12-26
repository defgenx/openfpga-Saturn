# SMPC LLE (HMCS400 + firmware read from ref/) vs SMPC_HLE: same bus traffic, vblank and pads; compare data and timing.
#   make -C sim smpc     (or make -C sim/smpc run)
ROOT := $(abspath ../..)
SRC  := $(ROOT)/src/fpga/saturn/Saturn
MIF  := $(ROOT)/ref/Saturn_MiSTer/rtl/Saturn/SMPC/smpc.mif
B    ?= build
# HLE=SMPC_SERV runs the SERV firmware implementation (firmware/smpc, built by make -C firmware/smpc) instead of SMPC_HLE
HLE ?= SMPC_HLE
ROMAW ?= 10
RAMAW ?= 6
ifeq ($(HLE),SMPC_SERV)
HLE_DEFS := "-DHLE_PARAMS=\#(.ROM_AW($(ROMAW)),.RAM_AW($(RAMAW)))"
endif
FWHEX := $(SRC)/smpc_fw.hex
SERVV := $(wildcard $(SRC)/CD/hle/serv/*.v) $(wildcard $(SRC)/SMPC_SERV/*.v)
FILES := $(SRC)/SMPC/HMCS400_pkg.sv $(SRC)/SMPC/HMCS400_core.sv $(SRC)/SMPC/HMCS400_mem.sv $(SRC)/SMPC/SMPC_pkg.sv \
         $(SRC)/SMPC/SMPC.sv $(SRC)/SMPC_HLE.sv $(SRC)/SMPC_SERV.sv $(SERVV)
VFLAGS := --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-UNOPTFLAT \
          -Wno-MULTIDRIVEN -Wno-INITIALDLY -Wno-PINMISSING -Wno-DEFPARAM --x-assign 0 --x-initial 0 -DSIM $(EXTRA_V) -DPOCKET_CUT_SMPC_HLE -DHLE_MOD=$(HLE) $(HLE_DEFS) -j 4

.PHONY: run hold map clean
run: $(B)/log.txt
	python3 tools/cmp.py $(B)/log.txt $(TOL)
# HLE=SMPC_SERV only: the INTBACK status bytes reach OREG shortly before SR changes (tb_smpc.sv +hold)
hold: $(B)/Vtb $(B)/smpc.hex $(wildcard $(FWHEX))
	cp $(FWHEX) $(B)/smpc_fw.hex 2>/dev/null || true
	cd $(B) && ./Vtb +hold > hold.txt && grep '^HOLD ' hold.txt && grep -q '^HOLD PASS' hold.txt

# button map of SMPC_SERV against a model (tb_map.sv)
map: $(FWHEX)
	mkdir -p $(B)/mobj && verilator $(filter-out $(HLE_DEFS),$(VFLAGS)) --top-module tb_map --Mdir $(B)/mobj -o ../Vmap $(SRC)/SMPC_SERV.sv $(SERVV) tb_map.sv
	cp $(FWHEX) $(B)/smpc_fw.hex && cd $(B) && for p in 0 1 2 3; do ./Vmap +PART=$$p > map$$p.txt & done; wait
	grep -h '^ERR\|^MODEL\|^MAP' $(B)/map[0-3].txt; test `grep -l '^MAP PASS' $(B)/map[0-3].txt | wc -l` -eq 4

$(B)/smpc.hex: $(MIF) tools/mif2hex.py
	mkdir -p $(B) && python3 tools/mif2hex.py $< $@
$(B)/Vtb: $(FILES) tb_smpc.sv ../sh2/tb/altera_models.sv
	mkdir -p $(B)/obj && verilator $(VFLAGS) --top-module tb_smpc --Mdir $(B)/obj -o ../Vtb ../sh2/tb/altera_models.sv $(FILES) tb_smpc.sv
$(B)/log.txt: $(B)/Vtb $(B)/smpc.hex $(wildcard $(FWHEX))
	cp $(FWHEX) $(B)/smpc_fw.hex 2>/dev/null || true
	cd $(B) && ./Vtb > log.txt
clean:
	rm -rf $(B)
