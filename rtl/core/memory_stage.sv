// Memory Stage (MEM): data memory access with byte enables and load extension.
// Naturally aligned accesses only (misaligned accesses are not supported).

import riscv_pkg::*;

module memory_stage (
  input  ex_mem_t     ex_mem,
  output logic [31:0] dmem_addr,
  output logic [31:0] dmem_wdata,
  output logic [3:0]  dmem_we,
  input  logic [31:0] dmem_rdata,
  output mem_wb_t     mem_wb_next
);

  logic [1:0]  off;
  logic [31:0] ld_shift, ld_val;

  assign off        = ex_mem.result[1:0];
  assign dmem_addr  = {ex_mem.result[31:2], 2'b00};
  assign dmem_wdata = ex_mem.store_data << {off, 3'b000};

  always_comb begin
    dmem_we = 4'b0000;
    if (ex_mem.valid && ex_mem.ctrl.mem_write) begin
      case (ex_mem.ctrl.funct3)
        FUNCT3_SB: dmem_we = 4'b0001 << off;
        FUNCT3_SH: dmem_we = 4'b0011 << off;
        default:   dmem_we = 4'b1111;
      endcase
    end
  end

  always_comb begin
    ld_shift = dmem_rdata >> {off, 3'b000};
    case (ex_mem.ctrl.funct3)
      FUNCT3_LB:  ld_val = {{24{ld_shift[7]}},  ld_shift[7:0]};
      FUNCT3_LH:  ld_val = {{16{ld_shift[15]}}, ld_shift[15:0]};
      FUNCT3_LBU: ld_val = {24'h0, ld_shift[7:0]};
      FUNCT3_LHU: ld_val = {16'h0, ld_shift[15:0]};
      default:    ld_val = dmem_rdata;
    endcase
  end

  always_comb begin
    mem_wb_next         = '0;
    mem_wb_next.valid   = ex_mem.valid;
    mem_wb_next.pc      = ex_mem.pc;
    mem_wb_next.instr   = ex_mem.instr;
    mem_wb_next.wb_data = ex_mem.ctrl.mem_read ? ld_val : ex_mem.result;
    mem_wb_next.rd_addr = ex_mem.rd_addr;
    mem_wb_next.ctrl    = ex_mem.ctrl;
    mem_wb_next.st_strb = dmem_we;
    mem_wb_next.st_addr = dmem_addr;
    mem_wb_next.st_data = dmem_wdata;
  end

endmodule : memory_stage
