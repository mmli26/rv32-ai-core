# RV32IMX ISA Extension Reference

## Overview

RV32IMX extends RISC-V RV32I with:
- **M extension:** Multiply and divide instructions (standard RISC-V)
- **Custom AI extension:** Six specialized AI operations for neural networks

This document provides complete ISA specification for the AI extension.

## AI Extension Encoding

### Instruction Format
All AI instructions use **R-type** format with opcode **0x0B** (custom-0):

```
31:25    24:20   19:15    14:12   11:7    6:0
funct7   rs2     rs1      funct3  rd      opcode
7 bits   5 bits  5 bits   3 bits  5 bits  7 bits
```

### Instruction Table

| Instruction | funct7 | rs2   | rs1   | funct3 | rd    | opcode | Semantics          |
|-------------|--------|-------|-------|--------|-------|--------|-------------------|
| AI.MAC      | 0x00   | rs2   | rs1   | 0x0    | rd    | 0x0B   | rd += rs1 * rs2   |
| AI.VDOT4    | 0x00   | rs2   | rs1   | 0x1    | rd    | 0x0B   | rd = VDOT(rs1,rs2)|
| AI.RELU     | 0x00   | -     | rs1   | 0x2    | rd    | 0x0B   | rd = max(0, rs1)  |
| AI.SMAX     | 0x00   | rs2   | rs1   | 0x3    | rd    | 0x0B   | rd = max(rs1,rs2) |
| AI.SMIN     | 0x00   | rs2   | rs1   | 0x4    | rd    | 0x0B   | rd = min(rs1,rs2) |
| AI.CLIP8    | 0x00   | -     | rs1   | 0x5    | rd    | 0x0B   | rd = clip(rs1,-128,127)|

**Note:** "-" indicates field is ignored/don't-care (typically 0).

## Instruction Semantics

### AI.MAC (Multiply-Accumulate)

**Syntax:** `AI.MAC rd, rs1, rs2`

**Semantics:**
```
rd = rd + (signed(rs1) * signed(rs2))
```

**Behavior:**
- Both operands treated as signed 32-bit integers
- Product is full 32-bit signed result
- Accumulates into rd (reads old rd value, adds product)
- Produces single 32-bit result, no overflow flags

**Timing:** Single cycle in EX (third register read port supplies the old `rd`)

**Assembly directive:**
```asm
.insn r 0x0b, 0, 0, rd, rs1, rs2
```

**Example:**
```asm
AI.MAC x5, x1, x2    # x5 = x5 + x1 * x2
```

---

### AI.VDOT4 (Vector Dot Product, 4x INT8)

**Syntax:** `AI.VDOT4 rd, rs1, rs2`

**Semantics:**
```
For i = 0..3:
  a[i] = sign_extend(rs1[(i*8+7):(i*8)], 32)
  b[i] = sign_extend(rs2[(i*8+7):(i*8)], 32)
result = a[0]*b[0] + a[1]*b[1] + a[2]*b[2] + a[3]*b[3]
rd = result
```

**Input packing (register layout):**
```
rs1[31:0] = [byte3 | byte2 | byte1 | byte0]
            [   7  |   6   |   5   |   4  ]  (indices)

rs2[31:0] = [byte3 | byte2 | byte1 | byte0]
            [   7  |   6   |   5   |   4  ]
```

**Each byte is sign-extended to 32-bit before multiplication.**

**Example computation:**
```
rs1 = 0x04030201  → a = [1, 2, 3, 4]
rs2 = 0x08070605  → b = [5, 6, 7, 8]
Product: 1*5 + 2*6 + 3*7 + 4*8 = 5 + 12 + 21 + 32 = 70 (0x46)
```

**Result range:** -256×4 to 127×4 (approximately -1024 to 32512 for typical INT8 values)

**Timing:** Single cycle

**Assembly directive:**
```asm
.insn r 0x0b, 1, 0, rd, rs1, rs2
```

**Use case:** INT8 neural network inference (quantized neural networks)

**Example:**
```asm
ADDI x1, x0, 0x04030201      # Load [1,2,3,4]
ADDI x2, x0, 0x08070605      # Load [5,6,7,8]
AI.VDOT4 x3, x1, x2          # x3 = dot product = 70
```

---

### AI.RELU (Rectified Linear Unit)

**Syntax:** `AI.RELU rd, rs1`

**Semantics:**
```
if (signed(rs1) < 0)
  rd = 0
else
  rd = rs1
```

**Behavior:**
- Single-operand activation function
- Zero-out negative values (common in neural networks)
- rs2 field ignored (typically 0)

**Timing:** Single cycle

**Assembly directive:**
```asm
.insn r 0x0b, 2, 0, rd, rs1, 0   # x0 as placeholder for rs2
```

**Example:**
```asm
ADDI x1, x0, -5          # x1 = -5
AI.RELU x2, x1           # x2 = max(0, -5) = 0
ADDI x3, x0, 10          # x3 = 10
AI.RELU x4, x3           # x4 = max(0, 10) = 10
```

**Use case:** Neural network activation function

---

### AI.SMAX (Signed Maximum)

**Syntax:** `AI.SMAX rd, rs1, rs2`

**Semantics:**
```
if (signed(rs1) >= signed(rs2))
  rd = rs1
else
  rd = rs2
```

**Behavior:**
- Returns algebraically larger signed integer
- Useful for pooling operations, value clamping
- Both operands treated as signed 32-bit

**Timing:** Single cycle

**Assembly directive:**
```asm
.insn r 0x0b, 3, 0, rd, rs1, rs2
```

**Example:**
```asm
ADDI x1, x0, -100         # x1 = -100
ADDI x2, x0, 50           # x2 = 50
AI.SMAX x3, x1, x2        # x3 = max(-100, 50) = 50

ADDI x4, x0, -200         # x4 = -200
ADDI x5, x0, -150         # x5 = -150
AI.SMAX x6, x4, x5        # x6 = max(-200, -150) = -150
```

**Use case:** Max pooling, range limiting in neural networks

---

### AI.SMIN (Signed Minimum)

**Syntax:** `AI.SMIN rd, rs1, rs2`

**Semantics:**
```
if (signed(rs1) <= signed(rs2))
  rd = rs1
else
  rd = rs2
```

**Behavior:**
- Returns algebraically smaller signed integer
- Complement to AI.SMAX
- Both operands treated as signed 32-bit

**Timing:** Single cycle

**Assembly directive:**
```asm
.insn r 0x0b, 4, 0, rd, rs1, rs2
```

**Example:**
```asm
ADDI x1, x0, -100         # x1 = -100
ADDI x2, x0, 50           # x2 = 50
AI.SMIN x3, x1, x2        # x3 = min(-100, 50) = -100

ADDI x4, x0, -200         # x4 = -200
ADDI x5, x0, -150         # x5 = -150
AI.SMIN x6, x4, x5        # x6 = min(-200, -150) = -200
```

**Use case:** Min pooling, saturation arithmetic

---

### AI.CLIP8 (8-bit Signed Clipping)

**Syntax:** `AI.CLIP8 rd, rs1`

**Semantics:**
```
if (signed(rs1) < -128)
  rd = -128  (0xFFFFFF80)
else if (signed(rs1) > 127)
  rd = 127   (0x0000007F)
else
  rd = rs1
```

**Behavior:**
- Clamps signed 32-bit value to 8-bit signed range [-128, 127]
- Result is sign-extended to 32 bits
- rs2 field ignored (typically 0)

**Timing:** Single cycle

**Assembly directive:**
```asm
.insn r 0x0b, 5, 0, rd, rs1, 0   # x0 as placeholder for rs2
```

**Example:**
```asm
ADDI x1, x0, 200          # x1 = 200
AI.CLIP8 x2, x1           # x2 = clip(200, -128, 127) = 127

LI x3, -300               # x3 = -300
AI.CLIP8 x4, x3           # x4 = clip(-300, -128, 127) = -128

ADDI x5, x0, 50           # x5 = 50
AI.CLIP8 x6, x5           # x6 = clip(50, -128, 127) = 50
```

**Use case:** INT8 saturation arithmetic, post-scaling quantization

---

## Example Programs

### Matrix-Vector Multiply (4x4 × 4, INT8 quantized)

```asm
# Compute y = M * x, where M is 4x4 matrix, x is 4-vector
# All values are INT8, results accumulated in INT32

# Setup matrix rows (each is 4 packed INT8 values)
LI x1, 0x0A090807       # Row 0: [7, 8, 9, 10]
LI x2, 0x0E0D0C0B       # Row 1: [11, 12, 13, 14]
LI x3, 0x12111009       # Row 2: [9, 16, 17, 18]
LI x4, 0x14131211       # Row 3: [17, 18, 19, 20]

# Input vector (4 INT8 values packed)
LI x5, 0x01020304       # x = [4, 3, 2, 1]

# Compute dot products for each row
AI.VDOT4 x10, x1, x5    # y[0] = row0 · x
AI.VDOT4 x11, x2, x5    # y[1] = row1 · x
AI.VDOT4 x12, x3, x5    # y[2] = row2 · x
AI.VDOT4 x13, x4, x5    # y[3] = row3 · x

# Store results to memory
SW x10, 0(x20)          # y[0] to memory[0]
SW x11, 4(x20)          # y[1] to memory[4]
SW x12, 8(x20)          # y[2] to memory[8]
SW x13, 12(x20)         # y[3] to memory[12]
```

### Activation Function with Pooling

```asm
# Apply ReLU and then max-pooling

# Load intermediate results (e.g., from convolution)
LI x1, -15              # a = -15
LI x2, 42               # b = 42
LI x3, -8               # c = -8
LI x4, 67               # d = 67

# Apply ReLU activation
AI.RELU x5, x1          # a' = ReLU(-15) = 0
AI.RELU x6, x2          # b' = ReLU(42) = 42
AI.RELU x7, x3          # c' = ReLU(-8) = 0
AI.RELU x8, x4          # d' = ReLU(67) = 67

# Max pooling (2x2 to 1x1)
AI.SMAX x9, x5, x6      # max(0, 42) = 42
AI.SMAX x10, x7, x8     # max(0, 67) = 67
AI.SMAX x11, x9, x10    # max(42, 67) = 67 → output

SW x11, 0(x20)          # Store pooled result
```

### Batch Normalization (Simplified)

```asm
# Scale, shift, and clip (common in INT8 neural networks)
# y = clip(x * scale + shift, -128, 127)

LI x1, 100              # x = 100
LI x2, 2                # scale = 2

# x * scale
MUL x3, x1, x2          # temp = 100 * 2 = 200

# Add shift
ADDI x4, x3, 10         # temp = 200 + 10 = 210

# Clip to INT8 range
AI.CLIP8 x5, x4         # y = clip(210, -128, 127) = 127

SW x5, 0(x20)           # Store result
```

### Accumulation (packed INT8 inner product)

`AI.MAC` multiplies two full 32-bit scalars; it does **not** operate on packed bytes.
For packed INT8 data, combine `AI.VDOT4` with an ordinary `ADD`:

```asm
ADDI x1, x0, 0          # x1 = 0 (accumulator)
LI x2, 0x05040302       # a = [2, 3, 4, 5]
LI x3, 0x09080706       # b = [6, 7, 8, 9]
AI.VDOT4 x6, x2, x3     # 2*6 + 3*7 + 4*8 + 5*9 = 110
ADD x1, x1, x6          # x1 = 110
LI x4, 0x0A090807       # c = [7, 8, 9, 10]
LI x5, 0x0D0C0B0A       # d = [10, 11, 12, 13]
AI.VDOT4 x6, x4, x5     # 378
ADD x1, x1, x6          # x1 = 488
```

For scalar (one element per register) data, `AI.MAC` accumulates in place:

```asm
AI.MAC x1, x2, x3       # x1 = x1 + x2 * x3
```

## Assembler Integration

### Using .insn Directive (GAS/LLVM)

For assemblers that don't yet recognize AI extension mnemonics, use `.insn r`:

```asm
.insn r 0x0b, funct3, 0, rd, rs1, rs2
```

**Examples:**
```asm
.insn r 0x0b, 0, 0, x5, x1, x2       # AI.MAC x5, x1, x2
.insn r 0x0b, 1, 0, x3, x1, x2       # AI.VDOT4 x3, x1, x2
.insn r 0x0b, 2, 0, x2, x1, 0        # AI.RELU x2, x1
.insn r 0x0b, 3, 0, x6, x1, x2       # AI.SMAX x6, x1, x2
.insn r 0x0b, 4, 0, x6, x1, x2       # AI.SMIN x6, x1, x2
.insn r 0x0b, 5, 0, x2, x1, 0        # AI.CLIP8 x2, x1
```

### Proposed Assembler Mnemonics

Once custom assemblers are updated, these mnemonics are available:

```asm
AI.MAC   rd, rs1, rs2
AI.VDOT4 rd, rs1, rs2
AI.RELU  rd, rs1
AI.SMAX  rd, rs1, rs2
AI.SMIN  rd, rs1, rs2
AI.CLIP8 rd, rs1
```

## Performance Characteristics

| Instruction | Latency | Throughput | Notes |
|------------|---------|-----------|-------|
| AI.MAC     | 1 cycle | 1 per cycle| Combinational, read-bypass needed |
| AI.VDOT4   | 1 cycle | 1 per cycle| Four multiply+accumulate combinational |
| AI.RELU    | 1 cycle | 1 per cycle| Simple comparison + mux |
| AI.SMAX    | 1 cycle | 1 per cycle| Signed comparison + mux |
| AI.SMIN    | 1 cycle | 1 per cycle| Signed comparison + mux |
| AI.CLIP8   | 1 cycle | 1 per cycle| Two comparisons + mux logic |

**All AI instructions execute in the ALU stage (EX) with single-cycle latency.**

## Interaction with Other Extensions

### With M Extension
- AI.MAC can be implemented alongside MUL for parallel execution
- AI.VDOT4 does its own multiply; MUL not needed for 4-wide INT8 ops
- No conflicts; both use ALU datapath

### With Standard RISC-V
- AI extension uses reserved custom-0 opcode (0x0B)
- Does not modify base integer behavior
- Fully compatible with RV32I and M extension

### Data Forwarding
- All AI instructions support standard data forwarding (EX→EX, MEM→EX)
- No special handling required

## Instruction Encoding Details

### Binary Layout Examples

**AI.MAC x5, x1, x2:**
```
Encoding: funct7=000000, rs2=x2(2), rs1=x1(1), funct3=000, rd=x5(5), opcode=0001011
Bits:     0000000 00010 00001 000 00101 0001011
Hex:      0x0020828B
```

**AI.VDOT4 x3, x1, x2:**
```
Encoding: funct7=000000, rs2=x2(2), rs1=x1(1), funct3=001, rd=x3(3), opcode=0001011
Bits:     0000000 00010 00001 001 00011 0001011
Hex:      0x0020918B
```

**AI.RELU x2, x1:**
```
Encoding: funct7=000000, rs2=x0(0), rs1=x1(1), funct3=010, rd=x2(2), opcode=0001011
Bits:     0000000 00000 00001 010 00010 0001011
Hex:      0x0000A10B
```

## Error Handling

The AI extension does not generate exceptions or fault conditions. Instead:
- **Divide by zero in AI.VDOT4:** Not applicable (multiplication only)
- **Overflow:** Results wrap (standard two's complement)
- **Invalid operands:** No special handling; follow RISC-V integer semantics

## Compatibility Notes

- **Decoders:** Must recognize opcode 0x0B as custom-0
- **Disassemblers:** Display AI.*  instructions with proper operand order
- **Simulators:** Implement full semantics for each instruction
- **Hardware:** All operations are combinational in the EX stage. `AI.MAC` additionally reads `rd` as a third source operand, so the core has a third register-file read port and forwards/stalls on `rd` exactly as it does for `rs1`/`rs2`.
