// Forwarding Unit: selects the newest value for each EX-stage source operand.
//   2'b00 = value read from the register file in ID
//   2'b01 = EX/MEM result   (instruction one ahead; never a load, see hazard_unit)
//   2'b10 = MEM/WB writeback value (instruction two ahead, including loads)
// The instruction three ahead is covered by the register file's write-through bypass.

import riscv_pkg::*;

module forward_unit (
  input  logic [4:0] ex_rs1,
  input  logic [4:0] ex_rs2,
  input  logic [4:0] ex_rs3,
  input  logic       mem_valid,
  input  logic       mem_reg_write,
  input  logic [4:0] mem_rd,
  input  logic       wb_valid,
  input  logic       wb_reg_write,
  input  logic [4:0] wb_rd,
  output logic [1:0] fwd_rs1,
  output logic [1:0] fwd_rs2,
  output logic [1:0] fwd_rs3
);

  function automatic logic [1:0] sel(input logic [4:0] src);
    if (src == 5'd0)                                    return 2'b00;
    else if (mem_valid && mem_reg_write && mem_rd == src) return 2'b01;
    else if (wb_valid  && wb_reg_write  && wb_rd  == src) return 2'b10;
    else                                                return 2'b00;
  endfunction

  assign fwd_rs1 = sel(ex_rs1);
  assign fwd_rs2 = sel(ex_rs2);
  assign fwd_rs3 = sel(ex_rs3);

endmodule : forward_unit
