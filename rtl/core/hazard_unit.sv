// Hazard Unit
//  * Load-use: a load in EX whose rd is a source of the instruction in ID.
//    -> hold PC and IF/ID for one cycle, insert a bubble into ID/EX.
//  * Redirect (branch/jump misprediction or FENCE.I resolved in EX):
//    -> squash IF/ID and ID/EX. A redirect overrides a load-use stall because the
//       stalled instruction is on the wrong path.

import riscv_pkg::*;

module hazard_unit (
  // Instruction in EX
  input  logic        ex_valid,
  input  logic        ex_mem_read,
  input  logic [4:0]  ex_rd,
  // Instruction in ID
  input  logic        id_valid,
  input  ctrl_t       id_ctrl,
  input  logic [4:0]  id_rs1,
  input  logic [4:0]  id_rs2,
  input  logic [4:0]  id_rs3,
  // Redirect from EX
  input  logic        redirect,

  output logic        load_use,
  output logic        stall_if,     // hold PC
  output logic        stall_id,     // hold IF/ID
  output logic        flush_if_id,  // squash IF/ID
  output logic        flush_id_ex   // bubble into ID/EX
);

  always_comb begin
    load_use = ex_valid && id_valid && ex_mem_read && (ex_rd != 5'd0) &&
               ((id_ctrl.uses_rs1 && id_rs1 == ex_rd) ||
                (id_ctrl.uses_rs2 && id_rs2 == ex_rd) ||
                (id_ctrl.uses_rs3 && id_rs3 == ex_rd));

    stall_if    = load_use && !redirect;
    stall_id    = load_use && !redirect;
    flush_if_id = redirect;
    flush_id_ex = redirect || load_use;
  end

endmodule : hazard_unit
