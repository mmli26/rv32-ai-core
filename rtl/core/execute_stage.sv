// Execute Stage (EX): operand forwarding, ALU, branch/jump resolution and
// misprediction detection. Purely combinational; EX/MEM register lives in riscv_core.

import riscv_pkg::*;

module execute_stage (
  input  id_ex_t      id_ex,
  input  logic [1:0]  fwd_rs1,
  input  logic [1:0]  fwd_rs2,
  input  logic [1:0]  fwd_rs3,
  input  logic [31:0] mem_fwd_data,   // EX/MEM result
  input  logic [31:0] wb_fwd_data,    // MEM/WB writeback value

  output ex_mem_t     ex_mem_next,

  // Control-flow resolution
  output logic        redirect,       // fetch must restart at redirect_pc
  output logic [31:0] redirect_pc,
  output logic        is_ctrl_flow,   // branch/JAL/JALR in EX (for predictor training/stats)
  output logic        actual_taken,
  output logic [31:0] actual_target
);

  ctrl_t c;
  assign c = id_ex.ctrl;

  function automatic logic [31:0] fwd(input logic [1:0] s, input logic [31:0] rf);
    case (s)
      2'b01:   return mem_fwd_data;
      2'b10:   return wb_fwd_data;
      default: return rf;
    endcase
  endfunction

  logic [31:0] rs1_v, rs2_v, rs3_v, alu_a, alu_b, alu_y, pc_plus4;
  logic        br_cond;

  assign rs1_v    = fwd(fwd_rs1, id_ex.rs1_data);
  assign rs2_v    = fwd(fwd_rs2, id_ex.rs2_data);
  assign rs3_v    = fwd(fwd_rs3, id_ex.rs3_data);
  assign alu_a    = c.alu_src_pc  ? id_ex.pc  : rs1_v;
  assign alu_b    = c.alu_src_imm ? id_ex.imm : rs2_v;
  assign pc_plus4 = id_ex.pc + 32'd4;

  alu u_alu (.a(alu_a), .b(alu_b), .acc(rs3_v), .alu_op(c.alu_op), .result(alu_y));

  always_comb begin
    case (c.funct3)
      FUNCT3_BEQ:  br_cond = (rs1_v == rs2_v);
      FUNCT3_BNE:  br_cond = (rs1_v != rs2_v);
      FUNCT3_BLT:  br_cond = ($signed(rs1_v) <  $signed(rs2_v));
      FUNCT3_BGE:  br_cond = ($signed(rs1_v) >= $signed(rs2_v));
      FUNCT3_BLTU: br_cond = (rs1_v <  rs2_v);
      FUNCT3_BGEU: br_cond = (rs1_v >= rs2_v);
      default:     br_cond = 1'b0;
    endcase
  end

  logic [31:0] next_pc_actual, next_pc_pred;

  always_comb begin
    is_ctrl_flow = id_ex.valid && (c.branch || c.jal || c.jalr);
    actual_taken = c.jal || c.jalr || (c.branch && br_cond);

    if (c.jalr) actual_target = (rs1_v + id_ex.imm) & ~32'd1;
    else        actual_target = id_ex.pc + id_ex.imm;

    next_pc_actual = actual_taken ? actual_target : pc_plus4;
    next_pc_pred   = id_ex.pred_taken ? id_ex.pred_target : pc_plus4;

    // Any disagreement between the predicted and actual next PC is a misprediction
    // (wrong direction, wrong target, or a stale BTB hit on a non-branch).
    // FENCE.I always refetches pc+4 so instructions written by earlier stores are seen.
    redirect    = id_ex.valid && ((next_pc_actual != next_pc_pred) || c.fence_i);
    redirect_pc = next_pc_actual;
  end

  always_comb begin
    ex_mem_next            = '0;
    ex_mem_next.valid      = id_ex.valid;
    ex_mem_next.pc         = id_ex.pc;
    ex_mem_next.instr      = id_ex.instr;
    ex_mem_next.result     = (c.jal || c.jalr) ? pc_plus4 : alu_y;
    ex_mem_next.store_data = rs2_v;
    ex_mem_next.rd_addr    = id_ex.rd_addr;
    ex_mem_next.ctrl       = c;
  end

endmodule : execute_stage
