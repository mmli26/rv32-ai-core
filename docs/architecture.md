# Microarchitecture

`riscv_core` (`rtl/core/riscv_top.sv`) is a single-issue, in-order, 5-stage RV32IM core
with a custom AI extension (`docs/isa_extension.md`). Everything described here is
exercised by the test flow in `sim/` (see the README's Verification section).

## Pipeline

```
        +-------+    +-------+    +-------+    +-------+    +-------+
 PC --> |  IF   | -> |  ID   | -> |  EX   | -> |  MEM  | -> |  WB   |
        +-------+    +-------+    +-------+    +-------+    +-------+
        BHT/BTB      decode       ALU, branch   load/store   regfile write,
        lookup       regfile x3   resolve,      byte enables retire trace
                     read         forwarding
```

The stage modules (`fetch_stage`, `decode_stage`, `execute_stage`, `memory_stage`) are
combinational. All four pipeline registers (`if_id`, `id_ex`, `ex_mem`, `mem_wb`,
types in `riscv_pkg.sv`) are held in `riscv_core`, so stall and flush control lives in
one place:

| Register | Load-use stall     | EX redirect | Otherwise |
|----------|--------------------|-------------|-----------|
| PC       | hold               | redirect PC | predicted next PC |
| IF/ID    | hold               | bubble      | advance |
| ID/EX    | bubble             | bubble      | advance |
| EX/MEM, MEM/WB | advance      | advance     | advance |

If a redirect and a load-use stall happen in the same cycle, the redirect wins, because
the stalled instruction is on the wrong path.

## Stages

**IF.** Holds the PC. Instruction memory is read combinationally. The branch predictor is
looked up with the same PC, and the prediction travels down the pipe with the instruction.

**ID.** `control_unit` produces a `ctrl_t` bundle and `imm_gen` the immediate. The register
file has three asynchronous read ports and one synchronous write port, with write-through
(a WB write is visible to an ID read in the same cycle). The third port reads `rd`, which
`AI.MAC` uses as its accumulator. Each source has a `uses_rsN` bit, so hazard and
forwarding logic only acts on registers an instruction really reads.

**EX.** Each of the three operands is forwarded independently:

| Select | Source | Covers |
|--------|--------|--------|
| `01` | EX/MEM result | producer 1 instruction ahead (never a load, see below) |
| `10` | MEM/WB writeback value | producer 2 ahead, including loads |
| `00` | value read in ID | producer 3+ ahead (register-file write-through) |

The ALU (`alu.sv`) does base, M-extension and AI operations in one cycle. Division is
combinational, which is a simulation-friendly simplification. Branch conditions are
computed directly on the forwarded operands. For JAL/JALR, the value carried down the
pipe is `pc+4`, so forwarding a link register needs no special case.

**MEM.** Word-aligned address, byte enables for SB/SH/SW, and sign/zero extension for
LB/LH/LBU/LHU. Accesses must be naturally aligned; misaligned accesses are not supported.

**WB.** Writes the register file and drives the retirement trace (`rvfi_*` ports): PC,
instruction, rd write, and store address/data/byte-enables for every committed instruction.

## Hazards

* **Load-use.** A load in EX whose `rd` is a used source (`rs1`, `rs2` or MAC `rd`) of the
  instruction in ID causes a 1-cycle stall (`hazard_unit.sv`).
* **Control.** Branches, JAL and JALR resolve in EX. The core compares the actual next PC
  with the predicted next PC. Any difference (wrong direction, wrong target, or a stale
  BTB hit) squashes IF/ID and ID/EX and redirects fetch, costing 2 cycles.
* **FENCE.I** always redirects to `pc+4`, so instructions modified by earlier stores are
  refetched. FENCE is a no-op.

## Branch predictor

`branch_predictor.sv` has 64 entries indexed by `PC[7:2]`:

* A BHT of 2-bit saturating counters, reset to weakly not-taken.
* A direct-mapped BTB with a full tag (`PC[31:8]`) and target.
* It predicts taken only on a BTB hit with the counter in a taken state.
* It is trained in EX for every branch, JAL and JALR. The counter is updated each time;
  the BTB is written when the instruction is taken.

Building with `-DNO_BPRED` gives a static not-taken baseline (`make bpred-compare`).

## Not implemented

There are no CSRs, exceptions, interrupts or privilege modes. SYSTEM instructions (ECALL,
EBREAK, CSR*) and other illegal encodings are not executed: they retire as no-ops with
`rvfi_illegal` set, and the testbench fails the run. Also missing: misaligned access, caches
(memory is an ideal single-cycle RAM), and a multi-cycle divider.

## Test SoC (`rtl/soc/soc_top.sv`)

| Address | Device |
|---------|--------|
| `0x0000_0000`–`0x0000_FFFF` | 64 KiB unified RAM (`rtl/memory/ram.sv`), loaded with `+program=` |
| `0x0001_0000` | TOHOST: write 1 = pass, `(n<<1)\|1` = fail test n |
| `0x0001_0004` | CYCLE: free-running cycle counter (read) |
| `0x0001_0008` | PUTCHAR: low byte printed by the testbench |
