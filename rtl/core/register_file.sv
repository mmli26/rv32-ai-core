// Register File: 32 x 32-bit, three asynchronous read ports, one synchronous write port.
// Write-through bypass: a value written in WB this cycle is visible to reads in ID
// this cycle, so no WB->ID forwarding path is needed elsewhere.
// The third read port supplies the accumulator (old rd value) for AI.MAC.

import riscv_pkg::*;

module register_file (
  input  logic                clk,
  input  logic [REG_BITS-1:0] rs1_addr,
  input  logic [REG_BITS-1:0] rs2_addr,
  input  logic [REG_BITS-1:0] rs3_addr,
  output logic [XLEN-1:0]     rs1_data,
  output logic [XLEN-1:0]     rs2_data,
  output logic [XLEN-1:0]     rs3_data,
  input  logic [REG_BITS-1:0] rd_addr,
  input  logic [XLEN-1:0]     rd_data,
  input  logic                we
);

  logic [XLEN-1:0] regs [1:31];

  always_ff @(posedge clk) begin
    if (we && rd_addr != 5'd0) regs[rd_addr] <= rd_data;
  end

  function automatic logic [XLEN-1:0] rd_port(input logic [REG_BITS-1:0] a);
    if (a == 5'd0)               return '0;
    else if (we && rd_addr == a) return rd_data;
    else                         return regs[a];
  endfunction

  assign rs1_data = rd_port(rs1_addr);
  assign rs2_data = rd_port(rs2_addr);
  assign rs3_data = rd_port(rs3_addr);

`ifndef SYNTHESIS
  initial for (int i = 1; i < 32; i++) regs[i] = '0;
`endif

endmodule : register_file
