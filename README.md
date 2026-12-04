# RV32IM + AI-Extension 5-Stage RISC-V Core

A 5-stage in-order RISC-V core in SystemVerilog. It implements RV32IM plus six custom
instructions for INT8 / neural-network kernels. It is verified with the official
`riscv-tests`, directed and random programs checked in lockstep against an instruction-set
simulator, and a mutation test showing that the checks catch injected pipeline bugs.

## What is implemented

* **ISA:** RV32I (without SYSTEM/CSR instructions) + M extension + custom-0 AI extension:
  `AI.MAC` (rd += rs1·rs2), `AI.VDOT4` (4×INT8 dot product), `AI.RELU`, `AI.SMAX`,
  `AI.SMIN`, `AI.CLIP8`. Encodings are in [docs/isa_extension.md](docs/isa_extension.md).
* **Pipeline:** IF/ID/EX/MEM/WB with:
  * EX/MEM→EX and MEM/WB→EX forwarding, plus register-file write-through
  * 1-cycle load-use stall
  * branches resolved in EX with a 2-cycle mispredict penalty
  * a 64-entry BHT (2-bit counters) and a 64-entry BTB
  * `AI.MAC` reads `rd` through a third register-file port, and that port has its own
    forwarding and stall logic
* **Not implemented:** CSRs, exceptions and interrupts, misaligned accesses, caches, and a
  multi-cycle divider. See [docs/architecture.md](docs/architecture.md).

## Verification

```bash
cd sim
make test       # riscv-tests + directed + 50 random seeds + C programs
make unit       # ALU unit testbench
make mutation   # inject 17 pipeline bugs, check each one is detected
```

All runs use the Verilator harness `sim/tb_soc.cpp`. For each program, it checks every
instruction the RTL retires against an independent C++ ISA model (`sim/iss.h`): PC,
instruction word, register write, and store address/data/byte-enables. The run fails on the
first mismatch, an illegal instruction, a hang, or a failure reported by the program.

| Suite | What it covers | Result |
|-------|----------------|--------|
| riscv-tests rv32ui + rv32um | Official ISA tests, built with a custom env (`sw/env/riscv_test.h`). `ma_data` (misaligned) is excluded. | 49 / 49 pass |
| Directed (`sw/tests/`) | Forwarding at every distance, load-use on every source, store-data forwarding, JALR on loaded targets, self-modifying code + FENCE.I, and AI-extension edge cases. AI tests check hard-coded expected values. | 2 / 2 pass |
| Random (`sw/gen_random.py`) | ~600-instruction streams over 8 registers: all ALU/M/AI ops, all load/store widths, forward branches, loops, calls | 50 / 50 seeds pass |
| C programs (`sw/programs/`) | clang -O2 output: INT8 FC layer (3 implementations cross-checked), sort, CRC-32, recursion | 2 / 2 pass |
| ALU unit (`tb/tb_alu.sv`) | Each ALU op, including divide by zero and overflow | 26 / 26 checks |
| Mutation (`sim/mutation_test.py`) | Bugs injected one at a time, including two bugs present in an earlier version of this core (AI.MAC accumulating `rs1`, AUIPC adding `rs1`) | 17 / 17 detected |

## Measurements

All numbers are from cycle-accurate RTL simulation (Verilator) of the test SoC: ideal
single-cycle memory, programs built with clang -O2 for rv32im. No synthesis or timing
results are claimed.

**AI extension: 64×64 INT8 fully-connected layer + ReLU + requantize** (`c-ai_bench`):

| Implementation | Cycles | Speedup |
|----------------|-------:|--------:|
| Plain C (RV32IM) | 34,052 | 1.0× |
| `AI.MAC` per element | 29,648 | 1.15× |
| `AI.VDOT4` + `AI.RELU` + `AI.CLIP8` | 3,679 | 9.3× |

`AI.MAC` helps little because the loop is dominated by byte loads and address arithmetic.
`AI.VDOT4` processes four packed bytes per load.

**Branch predictor vs. static not-taken** (`make bpred-compare`, whole program):

| Program | Predictor | Cycles | CPI | Mispredicted control-flow instrs |
|---------|-----------|-------:|----:|------------------:|
| c-ai_bench | BHT+BTB | 99,308 | 1.10 | 1.7 % |
| c-ai_bench | static | 125,988 | 1.39 | 89.7 % |
| c-branchy | BHT+BTB | 118,109 | 1.13 | 4.7 % |
| c-branchy | static | 143,640 | 1.37 | 53.4 % |

## Layout

```
rtl/core/     riscv_pkg, alu, control_unit, imm_gen, register_file, branch_predictor,
              hazard_unit, forward_unit, fetch/decode/execute/memory stages, riscv_top (riscv_core)
rtl/memory/   ram.sv (unified 64 KiB RAM)
rtl/soc/      soc_top.sv (core + RAM + TOHOST/CYCLE/PUTCHAR test registers)
sim/          Makefile, tb_soc.cpp (Verilator harness), iss.h (reference model),
              run_suite.sh, mutation_test.py, bin2hex.py, rtl.f
sw/           crt0.S, link.ld, env/ (riscv-tests env), include/, tests/ (directed asm),
              programs/ (C), gen_random.py
tb/           tb_alu.sv
third_party/  riscv-tests (git clone, used unmodified)
```

## Requirements

Verilator ≥ 5, clang + ld.lld with the RISC-V target (e.g. Homebrew `llvm`), Python 3.
`third_party/riscv-tests` comes from
`git clone --depth 1 https://github.com/riscv-software-src/riscv-tests third_party/riscv-tests`.
