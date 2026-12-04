# RISC-V AI processor: build + verification
#   make            build the Verilator model
#   make test       riscv-tests (rv32ui + rv32um) + directed + random lockstep + C programs
#   make unit       ALU unit testbench
#   make run PROG=../sw/build/foo.hex [ARGS=+trace]
# Requires: verilator >= 5, clang/ld.lld with the riscv32 target, python3.

ROOT      := $(abspath ..)
BUILD     := $(ROOT)/sim/build
SWB       := $(ROOT)/sw/build
VERILATOR ?= verilator
CLANG     ?= clang
OBJCOPY   ?= llvm-objcopy
PY        := python3 -I

RT_DIR    := $(ROOT)/third_party/riscv-tests/isa
RVCFLAGS  := --target=riscv32-unknown-elf -march=rv32im -mabi=ilp32 -nostdlib \
             -fuse-ld=lld -T $(ROOT)/sw/link.ld -Wl,--no-relax -mno-relax
SIMV      := $(BUILD)/obj/Vsoc_top
RTL_F     := $(ROOT)/sim/rtl.f
RTL_SRCS  := $(addprefix $(ROOT)/,$(shell cat $(RTL_F)))

# rv32ui tests run as-is; ma_data needs misaligned access support (not implemented).
RV32UI := $(filter-out ma_data,$(basename $(notdir $(wildcard $(RT_DIR)/rv32ui/*.S))))
RV32UM := $(basename $(notdir $(wildcard $(RT_DIR)/rv32um/*.S)))
DIRECTED := $(basename $(notdir $(wildcard $(ROOT)/sw/tests/*.S)))
CPROGS   := $(basename $(notdir $(wildcard $(ROOT)/sw/programs/*.c)))
NRANDOM  ?= 50

.PHONY: all model test unit run clean riscv-tests directed random cprogs bpred-compare mutation
all: model
model: $(SIMV)

$(SIMV): $(RTL_SRCS) $(ROOT)/sim/tb_soc.cpp $(ROOT)/sim/iss.h
	@mkdir -p $(BUILD)/obj
	cd $(ROOT) && $(VERILATOR) --cc --exe --build -j 0 -O2 --trace -Wno-fatal \
	  --top-module soc_top -Mdir $(BUILD)/obj -f $(RTL_F) sim/tb_soc.cpp \
	  -CFLAGS "-O2 -std=c++17 -I$(ROOT)/sim" >/dev/null

# ---- program builds ----
$(SWB)/rt-%.hex: $(RT_DIR)/rv32ui/%.S
	@mkdir -p $(SWB)
	$(CLANG) $(RVCFLAGS) -I$(ROOT)/sw/env -I$(RT_DIR)/macros/scalar $< -o $(SWB)/rt-$*.elf
	$(OBJCOPY) -O binary $(SWB)/rt-$*.elf $(SWB)/rt-$*.bin && $(PY) bin2hex.py $(SWB)/rt-$*.bin $@
$(SWB)/rtm-%.hex: $(RT_DIR)/rv32um/%.S
	@mkdir -p $(SWB)
	$(CLANG) $(RVCFLAGS) -I$(ROOT)/sw/env -I$(RT_DIR)/macros/scalar $< -o $(SWB)/rtm-$*.elf
	$(OBJCOPY) -O binary $(SWB)/rtm-$*.elf $(SWB)/rtm-$*.bin && $(PY) bin2hex.py $(SWB)/rtm-$*.bin $@
$(SWB)/dir-%.hex: $(ROOT)/sw/tests/%.S
	@mkdir -p $(SWB)
	$(CLANG) $(RVCFLAGS) -I$(ROOT)/sw/env -I$(ROOT)/sw/include $< -o $(SWB)/dir-$*.elf
	$(OBJCOPY) -O binary $(SWB)/dir-$*.elf $(SWB)/dir-$*.bin && $(PY) bin2hex.py $(SWB)/dir-$*.bin $@
$(SWB)/c-%.hex: $(ROOT)/sw/programs/%.c $(ROOT)/sw/crt0.S $(wildcard $(ROOT)/sw/include/*.h)
	@mkdir -p $(SWB)
	$(CLANG) $(RVCFLAGS) -O2 -ffreestanding -I$(ROOT)/sw/include $(ROOT)/sw/crt0.S $< -o $(SWB)/c-$*.elf
	$(OBJCOPY) -O binary $(SWB)/c-$*.elf $(SWB)/c-$*.bin && $(PY) bin2hex.py $(SWB)/c-$*.bin $@
$(SWB)/rand-%.hex: $(ROOT)/sw/gen_random.py
	@mkdir -p $(SWB)
	$(PY) $(ROOT)/sw/gen_random.py --seed $* > $(SWB)/rand-$*.S
	$(CLANG) $(RVCFLAGS) -I$(ROOT)/sw/env $(SWB)/rand-$*.S -o $(SWB)/rand-$*.elf
	$(OBJCOPY) -O binary $(SWB)/rand-$*.elf $(SWB)/rand-$*.bin && $(PY) bin2hex.py $(SWB)/rand-$*.bin $@

.PRECIOUS: $(SWB)/%.hex

# ---- suites ----
RT_HEX   := $(addprefix $(SWB)/rt-,$(addsuffix .hex,$(RV32UI))) $(addprefix $(SWB)/rtm-,$(addsuffix .hex,$(RV32UM)))
DIR_HEX  := $(addprefix $(SWB)/dir-,$(addsuffix .hex,$(DIRECTED)))
RAND_HEX := $(addprefix $(SWB)/rand-,$(addsuffix .hex,$(shell seq 1 $(NRANDOM))))
C_HEX    := $(addprefix $(SWB)/c-,$(addsuffix .hex,$(CPROGS)))

riscv-tests: $(SIMV) $(RT_HEX)
	@$(ROOT)/sim/run_suite.sh $(SIMV) "riscv-tests (rv32ui+rv32um)" $(RT_HEX)
directed: $(SIMV) $(DIR_HEX)
	@$(ROOT)/sim/run_suite.sh $(SIMV) "directed (hazards + AI ext)" $(DIR_HEX)
random: $(SIMV) $(RAND_HEX)
	@$(ROOT)/sim/run_suite.sh $(SIMV) "random lockstep ($(NRANDOM) seeds)" $(RAND_HEX)
cprogs: $(SIMV) $(C_HEX)
	@$(ROOT)/sim/run_suite.sh $(SIMV) "C programs (clang -O2)" $(C_HEX)

test: riscv-tests directed random cprogs

# Same programs on a build with the predictor disabled (static not-taken), for comparison.
SIMV_NOBP := $(BUILD)/obj_nobp/Vsoc_top
$(SIMV_NOBP): $(RTL_SRCS) $(ROOT)/sim/tb_soc.cpp $(ROOT)/sim/iss.h
	@mkdir -p $(BUILD)/obj_nobp
	cd $(ROOT) && $(VERILATOR) --cc --exe --build -j 0 -O2 -Wno-fatal -DNO_BPRED \
	  --top-module soc_top -Mdir $(BUILD)/obj_nobp -f $(RTL_F) sim/tb_soc.cpp \
	  -CFLAGS "-O2 -std=c++17 -I$(ROOT)/sim" >/dev/null
bpred-compare: $(SIMV) $(SIMV_NOBP) $(C_HEX)
	@for h in $(C_HEX); do \
	  printf "%-14s bht+btb: " $$(basename $$h .hex); $(SIMV) +program=$$h | grep ^cycles=; \
	  printf "%-14s static : " $$(basename $$h .hex); $(SIMV_NOBP) +program=$$h | grep ^cycles=; done

mutation: $(SIMV) $(RT_HEX) $(DIR_HEX) $(RAND_HEX) $(C_HEX)
	$(PY) mutation_test.py

run: $(SIMV)
	$(SIMV) +program=$(abspath $(PROG)) $(ARGS)

unit:
	@mkdir -p $(BUILD)/unit
	cd $(ROOT) && $(VERILATOR) --binary --timing -Wno-fatal -Mdir $(BUILD)/unit \
	  rtl/core/riscv_pkg.sv rtl/core/alu.sv tb/tb_alu.sv --top-module tb_alu >/dev/null
	$(BUILD)/unit/Vtb_alu

clean:
	rm -rf $(BUILD) $(SWB)
