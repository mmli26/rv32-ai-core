// RISC-V Processor Package
// Constants, opcodes, ALU operations, control bundle and pipeline register types.

package riscv_pkg;

  // ======== Constants ========
  localparam integer XLEN = 32;
  localparam integer REG_BITS = 5;
  localparam logic [31:0] PC_RESET = 32'h0;
  localparam logic [31:0] NOP_INSTR = 32'h0000_0013;  // addi x0, x0, 0

  // ======== RISC-V Opcodes (7 bits) ========
  localparam logic [6:0] OPCODE_R       = 7'h33;
  localparam logic [6:0] OPCODE_I_ALU   = 7'h13;
  localparam logic [6:0] OPCODE_LOAD    = 7'h03;
  localparam logic [6:0] OPCODE_STORE   = 7'h23;
  localparam logic [6:0] OPCODE_BRANCH  = 7'h63;
  localparam logic [6:0] OPCODE_LUI     = 7'h37;
  localparam logic [6:0] OPCODE_AUIPC   = 7'h17;
  localparam logic [6:0] OPCODE_JAL     = 7'h6F;
  localparam logic [6:0] OPCODE_JALR    = 7'h67;
  localparam logic [6:0] OPCODE_FENCE   = 7'h0F;  // FENCE / FENCE.I
  localparam logic [6:0] OPCODE_SYSTEM  = 7'h73;  // not implemented (no CSRs)
  localparam logic [6:0] OPCODE_CUSTOM0 = 7'h0B;  // custom AI extension

  // ======== Funct3: branches ========
  localparam logic [2:0] FUNCT3_BEQ  = 3'h0;
  localparam logic [2:0] FUNCT3_BNE  = 3'h1;
  localparam logic [2:0] FUNCT3_BLT  = 3'h4;
  localparam logic [2:0] FUNCT3_BGE  = 3'h5;
  localparam logic [2:0] FUNCT3_BLTU = 3'h6;
  localparam logic [2:0] FUNCT3_BGEU = 3'h7;

  // ======== Funct3: loads / stores ========
  localparam logic [2:0] FUNCT3_LB  = 3'h0;
  localparam logic [2:0] FUNCT3_LH  = 3'h1;
  localparam logic [2:0] FUNCT3_LW  = 3'h2;
  localparam logic [2:0] FUNCT3_LBU = 3'h4;
  localparam logic [2:0] FUNCT3_LHU = 3'h5;
  localparam logic [2:0] FUNCT3_SB  = 3'h0;
  localparam logic [2:0] FUNCT3_SH  = 3'h1;
  localparam logic [2:0] FUNCT3_SW  = 3'h2;

  // ======== Funct3: M extension ========
  localparam logic [2:0] FUNCT3_MUL    = 3'h0;
  localparam logic [2:0] FUNCT3_MULH   = 3'h1;
  localparam logic [2:0] FUNCT3_MULHSU = 3'h2;
  localparam logic [2:0] FUNCT3_MULHU  = 3'h3;
  localparam logic [2:0] FUNCT3_DIV    = 3'h4;
  localparam logic [2:0] FUNCT3_DIVU   = 3'h5;
  localparam logic [2:0] FUNCT3_REM    = 3'h6;
  localparam logic [2:0] FUNCT3_REMU   = 3'h7;
  localparam logic [6:0] FUNCT7_M_EXT  = 7'h01;

  // ======== Funct3: AI extension (custom-0) ========
  localparam logic [2:0] FUNCT3_AI_MAC    = 3'h0;  // rd = rd + rs1*rs2
  localparam logic [2:0] FUNCT3_AI_VDOT4  = 3'h1;  // 4x INT8 dot product
  localparam logic [2:0] FUNCT3_AI_RELU   = 3'h2;
  localparam logic [2:0] FUNCT3_AI_SMAX   = 3'h3;
  localparam logic [2:0] FUNCT3_AI_SMIN   = 3'h4;
  localparam logic [2:0] FUNCT3_AI_CLIP8  = 3'h5;

  // ======== ALU Operations ========
  typedef enum logic [4:0] {
    ALU_ADD      = 5'h00,
    ALU_SUB      = 5'h01,
    ALU_AND      = 5'h02,
    ALU_OR       = 5'h03,
    ALU_XOR      = 5'h04,
    ALU_SLL      = 5'h05,
    ALU_SRL      = 5'h06,
    ALU_SRA      = 5'h07,
    ALU_SLT      = 5'h08,
    ALU_SLTU     = 5'h09,
    ALU_LUI      = 5'h0A,
    ALU_MUL      = 5'h0B,
    ALU_MULH     = 5'h0C,
    ALU_MULHSU   = 5'h0D,
    ALU_MULHU    = 5'h0E,
    ALU_DIV      = 5'h0F,
    ALU_DIVU     = 5'h10,
    ALU_REM      = 5'h11,
    ALU_REMU     = 5'h12,
    ALU_AI_MAC   = 5'h13,
    ALU_AI_VDOT4 = 5'h14,
    ALU_AI_RELU  = 5'h15,
    ALU_AI_SMAX  = 5'h16,
    ALU_AI_SMIN  = 5'h17,
    ALU_AI_CLIP8 = 5'h18
  } alu_op_t;

  // ======== Decoded control bundle ========
  typedef struct packed {
    logic    reg_write;   // writes rd
    logic    mem_read;    // load
    logic    mem_write;   // store
    logic    alu_src_pc;  // ALU operand A = PC (AUIPC)
    logic    alu_src_imm; // ALU operand B = immediate
    logic    branch;      // conditional branch
    logic    jal;
    logic    jalr;
    logic    fence_i;     // forces a refetch of pc+4
    logic    uses_rs1;
    logic    uses_rs2;
    logic    uses_rs3;    // AI.MAC reads rd as accumulator
    logic    illegal;
    alu_op_t alu_op;
    logic [2:0] funct3;
  } ctrl_t;

  // ======== Pipeline registers ========
  typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] instr;
    logic        pred_taken;
    logic [31:0] pred_target;
  } if_id_t;

  typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] instr;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] rs3_data;
    logic [31:0] imm;
    logic [4:0]  rs1_addr;
    logic [4:0]  rs2_addr;
    logic [4:0]  rs3_addr;
    logic [4:0]  rd_addr;
    ctrl_t       ctrl;
    logic        pred_taken;
    logic [31:0] pred_target;
  } id_ex_t;

  typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] instr;
    logic [31:0] result;      // ALU result, or PC+4 for JAL/JALR, or address for loads/stores
    logic [31:0] store_data;  // forwarded rs2 value
    logic [4:0]  rd_addr;
    ctrl_t       ctrl;
  } ex_mem_t;

  typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] instr;
    logic [31:0] wb_data;     // final value written to rd
    logic [4:0]  rd_addr;
    ctrl_t       ctrl;
    // Store info carried only for the retirement trace
    logic [3:0]  st_strb;
    logic [31:0] st_addr;
    logic [31:0] st_data;
  } mem_wb_t;

endpackage : riscv_pkg
