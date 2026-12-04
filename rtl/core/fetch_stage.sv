// Fetch Stage (IF): owns the PC. Next-PC priority: EX redirect > load-use stall > prediction.

import riscv_pkg::*;

module fetch_stage (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        stall,
  input  logic        redirect,
  input  logic [31:0] redirect_pc,
  input  logic        pred_taken,
  input  logic [31:0] pred_target,
  output logic [31:0] pc
);

  logic [31:0] next_pc;

  always_comb begin
    if (redirect)        next_pc = redirect_pc;
    else if (stall)      next_pc = pc;
    else if (pred_taken) next_pc = pred_target;
    else                 next_pc = pc + 32'd4;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) pc <= PC_RESET;
    else        pc <= next_pc;
  end

endmodule : fetch_stage
