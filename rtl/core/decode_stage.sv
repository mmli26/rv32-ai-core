// Decode Stage (ID): decode, immediate generation, register file read (3 ports).
// Purely combinational apart from the register file; the ID/EX register lives in riscv_core.

import riscv_pkg::*;

module decode_stage (
  input  logic        clk,
  input  if_id_t      if_id,
  // Writeback port into the register file
  input  logic [4:0]  wb_rd_addr,
  input  logic [31:0] wb_rd_data,
  input  logic        wb_we,
  output id_ex_t      id_ex_next
);

  ctrl_t       ctrl;
  logic [31:0] imm, rs1_data, rs2_data, rs3_data;
  logic [4:0]  rs1, rs2, rs3;

  assign rs1 = if_id.instr[19:15];
  assign rs2 = if_id.instr[24:20];
  assign rs3 = if_id.instr[11:7];   // AI.MAC accumulator = rd

  control_unit u_ctrl (.instr(if_id.instr), .ctrl(ctrl));
  imm_gen      u_imm  (.instr(if_id.instr), .imm(imm));

  register_file u_rf (
    .clk      (clk),
    .rs1_addr (rs1), .rs2_addr (rs2), .rs3_addr (rs3),
    .rs1_data (rs1_data), .rs2_data (rs2_data), .rs3_data (rs3_data),
    .rd_addr  (wb_rd_addr), .rd_data (wb_rd_data), .we (wb_we)
  );

  always_comb begin
    id_ex_next             = '0;
    id_ex_next.valid       = if_id.valid;
    id_ex_next.pc          = if_id.pc;
    id_ex_next.instr       = if_id.instr;
    id_ex_next.rs1_data    = rs1_data;
    id_ex_next.rs2_data    = rs2_data;
    id_ex_next.rs3_data    = rs3_data;
    id_ex_next.imm         = imm;
    id_ex_next.rs1_addr    = ctrl.uses_rs1 ? rs1 : 5'd0;
    id_ex_next.rs2_addr    = ctrl.uses_rs2 ? rs2 : 5'd0;
    id_ex_next.rs3_addr    = ctrl.uses_rs3 ? rs3 : 5'd0;
    id_ex_next.rd_addr     = if_id.instr[11:7];
    id_ex_next.ctrl        = if_id.valid ? ctrl : '0;
    id_ex_next.pred_taken  = if_id.pred_taken;
    id_ex_next.pred_target = if_id.pred_target;
  end

endmodule : decode_stage
