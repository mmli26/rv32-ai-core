// ALU: base RV32I ops, M extension (single-cycle, combinational), AI extension ops.

import riscv_pkg::*;

module alu (
  input  logic [31:0] a,
  input  logic [31:0] b,
  input  logic [31:0] acc,      // accumulator for AI.MAC (old rd value)
  input  alu_op_t     alu_op,
  output logic [31:0] result
);

  logic signed [63:0] prod_ss;
  logic signed [63:0] prod_su;
  logic        [63:0] prod_uu;
  logic signed [31:0] dot4;

  always_comb begin
    prod_ss = $signed({{32{a[31]}}, a}) * $signed({{32{b[31]}}, b});
    prod_su = $signed({{32{a[31]}}, a}) * $signed({32'h0, b});
    prod_uu = {32'h0, a} * {32'h0, b};
    dot4    = $signed({{24{a[7]}},  a[7:0]})   * $signed({{24{b[7]}},  b[7:0]})
            + $signed({{24{a[15]}}, a[15:8]})  * $signed({{24{b[15]}}, b[15:8]})
            + $signed({{24{a[23]}}, a[23:16]}) * $signed({{24{b[23]}}, b[23:16]})
            + $signed({{24{a[31]}}, a[31:24]}) * $signed({{24{b[31]}}, b[31:24]});
  end

  always_comb begin
    case (alu_op)
      ALU_ADD:    result = a + b;
      ALU_SUB:    result = a - b;
      ALU_AND:    result = a & b;
      ALU_OR:     result = a | b;
      ALU_XOR:    result = a ^ b;
      ALU_SLL:    result = a << b[4:0];
      ALU_SRL:    result = a >> b[4:0];
      ALU_SRA:    result = $unsigned($signed(a) >>> b[4:0]);
      ALU_SLT:    result = {31'h0, $signed(a) < $signed(b)};
      ALU_SLTU:   result = {31'h0, a < b};
      ALU_LUI:    result = b;

      ALU_MUL:    result = prod_ss[31:0];
      ALU_MULH:   result = prod_ss[63:32];
      ALU_MULHSU: result = prod_su[63:32];
      ALU_MULHU:  result = prod_uu[63:32];

      // Division semantics follow the RISC-V spec (no traps).
      ALU_DIV:
        if (b == 32'h0)                              result = 32'hFFFF_FFFF;
        else if (a == 32'h8000_0000 && b == 32'hFFFF_FFFF) result = 32'h8000_0000;
        else                                         result = $unsigned($signed(a) / $signed(b));
      ALU_DIVU:
        if (b == 32'h0) result = 32'hFFFF_FFFF;
        else            result = a / b;
      ALU_REM:
        if (b == 32'h0)                              result = a;
        else if (a == 32'h8000_0000 && b == 32'hFFFF_FFFF) result = 32'h0;
        else                                         result = $unsigned($signed(a) % $signed(b));
      ALU_REMU:
        if (b == 32'h0) result = a;
        else            result = a % b;

      ALU_AI_MAC:   result = acc + prod_ss[31:0];
      ALU_AI_VDOT4: result = $unsigned(dot4);
      ALU_AI_RELU:  result = a[31] ? 32'h0 : a;
      ALU_AI_SMAX:  result = ($signed(a) >= $signed(b)) ? a : b;
      ALU_AI_SMIN:  result = ($signed(a) <= $signed(b)) ? a : b;
      ALU_AI_CLIP8:
        if ($signed(a) < -32'sd128)      result = 32'hFFFF_FF80;
        else if ($signed(a) > 32'sd127)  result = 32'h0000_007F;
        else                             result = a;

      default:    result = 32'h0;
    endcase
  end

endmodule : alu
