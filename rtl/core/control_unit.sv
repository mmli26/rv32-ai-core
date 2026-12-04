// Control Unit: decodes an instruction into the ctrl_t bundle.

import riscv_pkg::*;

module control_unit (
  input  logic [31:0] instr,
  output ctrl_t       ctrl
);

  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;

  assign opcode = instr[6:0];
  assign funct3 = instr[14:12];
  assign funct7 = instr[31:25];

  always_comb begin
    ctrl        = '0;
    ctrl.funct3 = funct3;
    ctrl.alu_op = ALU_ADD;

    case (opcode)
      OPCODE_R: begin
        ctrl.reg_write = 1'b1;
        ctrl.uses_rs1  = 1'b1;
        ctrl.uses_rs2  = 1'b1;
        case (funct7)
          7'h00:
            case (funct3)
              3'h0: ctrl.alu_op = ALU_ADD;
              3'h1: ctrl.alu_op = ALU_SLL;
              3'h2: ctrl.alu_op = ALU_SLT;
              3'h3: ctrl.alu_op = ALU_SLTU;
              3'h4: ctrl.alu_op = ALU_XOR;
              3'h5: ctrl.alu_op = ALU_SRL;
              3'h6: ctrl.alu_op = ALU_OR;
              default: ctrl.alu_op = ALU_AND;
            endcase
          7'h20:
            case (funct3)
              3'h0: ctrl.alu_op = ALU_SUB;
              3'h5: ctrl.alu_op = ALU_SRA;
              default: ctrl.illegal = 1'b1;
            endcase
          FUNCT7_M_EXT:
            case (funct3)
              FUNCT3_MUL:    ctrl.alu_op = ALU_MUL;
              FUNCT3_MULH:   ctrl.alu_op = ALU_MULH;
              FUNCT3_MULHSU: ctrl.alu_op = ALU_MULHSU;
              FUNCT3_MULHU:  ctrl.alu_op = ALU_MULHU;
              FUNCT3_DIV:    ctrl.alu_op = ALU_DIV;
              FUNCT3_DIVU:   ctrl.alu_op = ALU_DIVU;
              FUNCT3_REM:    ctrl.alu_op = ALU_REM;
              default:       ctrl.alu_op = ALU_REMU;
            endcase
          default: ctrl.illegal = 1'b1;
        endcase
      end

      OPCODE_I_ALU: begin
        ctrl.reg_write   = 1'b1;
        ctrl.uses_rs1    = 1'b1;
        ctrl.alu_src_imm = 1'b1;
        case (funct3)
          3'h0: ctrl.alu_op = ALU_ADD;
          3'h2: ctrl.alu_op = ALU_SLT;
          3'h3: ctrl.alu_op = ALU_SLTU;
          3'h4: ctrl.alu_op = ALU_XOR;
          3'h6: ctrl.alu_op = ALU_OR;
          3'h7: ctrl.alu_op = ALU_AND;
          3'h1: begin
            ctrl.alu_op = ALU_SLL;
            if (funct7 != 7'h00) ctrl.illegal = 1'b1;
          end
          default: begin  // 3'h5: SRLI / SRAI
            if (funct7 == 7'h00)      ctrl.alu_op = ALU_SRL;
            else if (funct7 == 7'h20) ctrl.alu_op = ALU_SRA;
            else                      ctrl.illegal = 1'b1;
          end
        endcase
      end

      OPCODE_LOAD: begin
        ctrl.reg_write   = 1'b1;
        ctrl.mem_read    = 1'b1;
        ctrl.uses_rs1    = 1'b1;
        ctrl.alu_src_imm = 1'b1;
        if (funct3 == 3'h3 || funct3 == 3'h6 || funct3 == 3'h7) ctrl.illegal = 1'b1;
      end

      OPCODE_STORE: begin
        ctrl.mem_write   = 1'b1;
        ctrl.uses_rs1    = 1'b1;
        ctrl.uses_rs2    = 1'b1;
        ctrl.alu_src_imm = 1'b1;
        if (funct3 > 3'h2) ctrl.illegal = 1'b1;
      end

      OPCODE_BRANCH: begin
        ctrl.branch   = 1'b1;
        ctrl.uses_rs1 = 1'b1;
        ctrl.uses_rs2 = 1'b1;
        if (funct3 == 3'h2 || funct3 == 3'h3) ctrl.illegal = 1'b1;
      end

      OPCODE_JAL: begin
        ctrl.jal       = 1'b1;
        ctrl.reg_write = 1'b1;
      end

      OPCODE_JALR: begin
        ctrl.jalr      = 1'b1;
        ctrl.reg_write = 1'b1;
        ctrl.uses_rs1  = 1'b1;
        if (funct3 != 3'h0) ctrl.illegal = 1'b1;
      end

      OPCODE_LUI: begin
        ctrl.reg_write   = 1'b1;
        ctrl.alu_src_imm = 1'b1;
        ctrl.alu_op      = ALU_LUI;
      end

      OPCODE_AUIPC: begin
        ctrl.reg_write   = 1'b1;
        ctrl.alu_src_pc  = 1'b1;
        ctrl.alu_src_imm = 1'b1;
        ctrl.alu_op      = ALU_ADD;
      end

      OPCODE_FENCE: begin
        // FENCE is a no-op on this in-order, single-memory core.
        // FENCE.I flushes the pipeline so later instructions are refetched.
        if (funct3 == 3'h1)      ctrl.fence_i = 1'b1;
        else if (funct3 != 3'h0) ctrl.illegal = 1'b1;
      end

      OPCODE_CUSTOM0: begin
        ctrl.reg_write = 1'b1;
        ctrl.uses_rs1  = 1'b1;
        if (funct7 != 7'h00) ctrl.illegal = 1'b1;
        case (funct3)
          FUNCT3_AI_MAC: begin
            ctrl.alu_op   = ALU_AI_MAC;
            ctrl.uses_rs2 = 1'b1;
            ctrl.uses_rs3 = 1'b1;
          end
          FUNCT3_AI_VDOT4: begin ctrl.alu_op = ALU_AI_VDOT4; ctrl.uses_rs2 = 1'b1; end
          FUNCT3_AI_RELU:  ctrl.alu_op = ALU_AI_RELU;
          FUNCT3_AI_SMAX:  begin ctrl.alu_op = ALU_AI_SMAX; ctrl.uses_rs2 = 1'b1; end
          FUNCT3_AI_SMIN:  begin ctrl.alu_op = ALU_AI_SMIN; ctrl.uses_rs2 = 1'b1; end
          FUNCT3_AI_CLIP8: ctrl.alu_op = ALU_AI_CLIP8;
          default:         ctrl.illegal = 1'b1;
        endcase
      end

      // SYSTEM (ECALL/EBREAK/CSR*) is not implemented: no CSRs or traps.
      default: ctrl.illegal = 1'b1;
    endcase

    // Illegal instructions become architectural no-ops; the core reports them
    // on the retirement port so the testbench can fail the run.
    if (ctrl.illegal) begin
      ctrl.reg_write = 1'b0;
      ctrl.mem_read  = 1'b0;
      ctrl.mem_write = 1'b0;
      ctrl.branch    = 1'b0;
      ctrl.jal       = 1'b0;
      ctrl.jalr      = 1'b0;
      ctrl.fence_i   = 1'b0;
      ctrl.uses_rs1  = 1'b0;
      ctrl.uses_rs2  = 1'b0;
      ctrl.uses_rs3  = 1'b0;
    end
  end

endmodule : control_unit
