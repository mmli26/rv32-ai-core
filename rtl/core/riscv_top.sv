// riscv_core: 5-stage in-order RV32IM + custom AI extension.
//   IF -> ID -> EX -> MEM -> WB, all pipeline registers live in this module.
//   * Forwarding EX/MEM->EX and MEM/WB->EX, register-file write-through for WB->ID.
//   * 1-cycle load-use stall.
//   * Branches/jumps resolve in EX; BHT+BTB prediction in IF; 2-cycle mispredict penalty.
//   * Retirement port (WB) exposes every committed instruction for lockstep checking.

import riscv_pkg::*;

module riscv_core (
  input  logic        clk,
  input  logic        rst_n,

  // Instruction memory port (combinational read)
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,

  // Data memory port (combinational read, synchronous byte-enabled write)
  output logic [31:0] dmem_addr,
  output logic [31:0] dmem_wdata,
  output logic [3:0]  dmem_we,
  output logic        dmem_re,
  input  logic [31:0] dmem_rdata,

  // Retirement trace (one instruction per cycle at most)
  output logic        rvfi_valid,
  output logic [31:0] rvfi_pc,
  output logic [31:0] rvfi_instr,
  output logic        rvfi_illegal,
  output logic [4:0]  rvfi_rd_addr,
  output logic        rvfi_rd_we,
  output logic [31:0] rvfi_rd_wdata,
  output logic [3:0]  rvfi_mem_wstrb,
  output logic [31:0] rvfi_mem_addr,
  output logic [31:0] rvfi_mem_wdata,

  // Performance events (pulses, one per cycle)
  output logic        ev_ctrl_flow,   // branch/JAL/JALR resolved in EX
  output logic        ev_branch,      // conditional branch resolved in EX
  output logic        ev_mispredict,  // redirect caused by a control-flow instruction
  output logic        ev_load_use     // load-use stall cycle
);

  if_id_t  if_id,  if_id_n;
  id_ex_t  id_ex,  id_ex_n;
  ex_mem_t ex_mem, ex_mem_n;
  mem_wb_t mem_wb;
  mem_wb_t mem_wb_n;

  logic        stall_if, stall_id, flush_if_id, flush_id_ex, load_use;
  logic        redirect, is_ctrl_flow, actual_taken;
  logic [31:0] redirect_pc, actual_target;
  logic [1:0]  fwd_rs1, fwd_rs2, fwd_rs3;
  logic [31:0] pc_if;
  logic        pred_taken;
  logic [31:0] pred_target;

  // Writeback
  logic        wb_we;
  assign wb_we = mem_wb.valid && mem_wb.ctrl.reg_write && (mem_wb.rd_addr != 5'd0);

  // ======== IF ========
  fetch_stage u_if (
    .clk(clk), .rst_n(rst_n),
    .stall(stall_if), .redirect(redirect), .redirect_pc(redirect_pc),
    .pred_taken(pred_taken), .pred_target(pred_target),
    .pc(pc_if)
  );

  branch_predictor u_bp (
    .clk(clk), .rst_n(rst_n),
    .pc_if(pc_if), .pred_taken(pred_taken), .pred_target(pred_target),
    .train_valid(is_ctrl_flow), .train_pc(id_ex.pc),
    .train_taken(actual_taken), .train_target(actual_target)
  );

  assign imem_addr = pc_if;

  always_comb begin
    if_id_n.valid       = 1'b1;
    if_id_n.pc          = pc_if;
    if_id_n.instr       = imem_rdata;
    if_id_n.pred_taken  = pred_taken;
    if_id_n.pred_target = pred_target;
  end

  // ======== ID ========
  decode_stage u_id (
    .clk(clk), .if_id(if_id),
    .wb_rd_addr(mem_wb.rd_addr), .wb_rd_data(mem_wb.wb_data), .wb_we(wb_we),
    .id_ex_next(id_ex_n)
  );

  hazard_unit u_hz (
    .ex_valid(id_ex.valid), .ex_mem_read(id_ex.ctrl.mem_read), .ex_rd(id_ex.rd_addr),
    .id_valid(if_id.valid), .id_ctrl(id_ex_n.ctrl),
    .id_rs1(id_ex_n.rs1_addr), .id_rs2(id_ex_n.rs2_addr), .id_rs3(id_ex_n.rs3_addr),
    .redirect(redirect),
    .load_use(load_use), .stall_if(stall_if), .stall_id(stall_id),
    .flush_if_id(flush_if_id), .flush_id_ex(flush_id_ex)
  );

  // ======== EX ========
  forward_unit u_fwd (
    .ex_rs1(id_ex.rs1_addr), .ex_rs2(id_ex.rs2_addr), .ex_rs3(id_ex.rs3_addr),
    .mem_valid(ex_mem.valid), .mem_reg_write(ex_mem.ctrl.reg_write), .mem_rd(ex_mem.rd_addr),
    .wb_valid(mem_wb.valid),  .wb_reg_write(mem_wb.ctrl.reg_write),  .wb_rd(mem_wb.rd_addr),
    .fwd_rs1(fwd_rs1), .fwd_rs2(fwd_rs2), .fwd_rs3(fwd_rs3)
  );

  execute_stage u_ex (
    .id_ex(id_ex), .fwd_rs1(fwd_rs1), .fwd_rs2(fwd_rs2), .fwd_rs3(fwd_rs3),
    .mem_fwd_data(ex_mem.result), .wb_fwd_data(mem_wb.wb_data),
    .ex_mem_next(ex_mem_n),
    .redirect(redirect), .redirect_pc(redirect_pc),
    .is_ctrl_flow(is_ctrl_flow), .actual_taken(actual_taken), .actual_target(actual_target)
  );

  // ======== MEM ========
  memory_stage u_mem (
    .ex_mem(ex_mem),
    .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_we(dmem_we),
    .dmem_rdata(dmem_rdata),
    .mem_wb_next(mem_wb_n)
  );
  assign dmem_re = ex_mem.valid && ex_mem.ctrl.mem_read;

  // ======== Pipeline registers ========
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      if_id  <= '0;
      id_ex  <= '0;
      ex_mem <= '0;
      mem_wb <= '0;
    end else begin
      if (flush_if_id)    if_id <= '0;
      else if (!stall_id) if_id <= if_id_n;

      if (flush_id_ex)    id_ex <= '0;
      else                id_ex <= id_ex_n;

      ex_mem <= ex_mem_n;
      mem_wb <= mem_wb_n;
    end
  end

  // ======== Retirement trace (WB) ========
  assign rvfi_valid     = mem_wb.valid;
  assign rvfi_pc        = mem_wb.pc;
  assign rvfi_instr     = mem_wb.instr;
  assign rvfi_illegal   = mem_wb.ctrl.illegal;
  assign rvfi_rd_addr   = mem_wb.rd_addr;
  assign rvfi_rd_we     = wb_we;
  assign rvfi_rd_wdata  = mem_wb.wb_data;
  assign rvfi_mem_wstrb = mem_wb.st_strb;
  assign rvfi_mem_addr  = mem_wb.st_addr;
  assign rvfi_mem_wdata = mem_wb.st_data;

  // ======== Performance events ========
  assign ev_ctrl_flow  = is_ctrl_flow;
  assign ev_branch     = id_ex.valid && id_ex.ctrl.branch;
  assign ev_mispredict = redirect && is_ctrl_flow;
  assign ev_load_use   = load_use && !redirect;

endmodule : riscv_core
