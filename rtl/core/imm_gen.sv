// Immediate Generator
// Decodes instruction and generates sign-extended immediate value
// Supports I-type, S-type, B-type, U-type, and J-type immediates

import riscv_pkg::*;

module imm_gen (
  input  logic [31:0] instr,
  output logic [31:0] imm
);

  logic [6:0] opcode;
  assign opcode = instr[6:0];

  always_comb begin
    case (opcode)
      // I-type: sign_ext(instr[31:20])
      OPCODE_I_ALU, OPCODE_LOAD, OPCODE_JALR, OPCODE_SYSTEM: begin
        imm = {{20{instr[31]}}, instr[31:20]};
      end

      // S-type: sign_ext({instr[31:25], instr[11:7]})
      OPCODE_STORE: begin
        imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      end

      // B-type: sign_ext({instr[31], instr[7], instr[30:25], instr[11:8], 1'b0})
      OPCODE_BRANCH: begin
        imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
      end

      // U-type: {instr[31:12], 12'b0}
      OPCODE_LUI, OPCODE_AUIPC: begin
        imm = {instr[31:12], 12'h0};
      end

      // J-type: sign_ext({instr[31], instr[19:12], instr[20], instr[30:21], 1'b0})
      OPCODE_JAL: begin
        imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
      end

      // Custom extension: treat as I-type
      OPCODE_CUSTOM0: begin
        imm = {{20{instr[31]}}, instr[31:20]};
      end

      default: begin
        imm = 32'h0;
      end
    endcase
  end

endmodule : imm_gen
