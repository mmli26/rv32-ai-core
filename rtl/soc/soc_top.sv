// soc_top: riscv_core + 64 KiB unified RAM + three test MMIO registers.
//   0x0001_0000  TOHOST  (W)  nonzero write ends simulation: 1 = pass, (n<<1)|1 = fail test n
//   0x0001_0004  CYCLE   (R)  free-running cycle counter (for in-program measurements)
//   0x0001_0008  PUTCHAR (W)  low byte is printed by the testbench
// RAM occupies 0x0000_0000 - 0x0000_FFFF.

module soc_top (
  input  logic        clk,
  input  logic        rst_n,

  output logic        tohost_valid,
  output logic [31:0] tohost_data,
  output logic        putchar_valid,
  output logic [7:0]  putchar_data,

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

  output logic        ev_ctrl_flow,
  output logic        ev_branch,
  output logic        ev_mispredict,
  output logic        ev_load_use
);

  localparam logic [31:0] TOHOST_ADDR  = 32'h0001_0000;
  localparam logic [31:0] CYCLE_ADDR   = 32'h0001_0004;
  localparam logic [31:0] PUTCHAR_ADDR = 32'h0001_0008;

  logic [31:0] imem_addr, imem_rdata;
  logic [31:0] dmem_addr, dmem_wdata, dmem_rdata, ram_rdata;
  logic [3:0]  dmem_we;
  logic        dmem_re;
  logic        is_ram;
  logic [31:0] cycle;

  riscv_core u_core (
    .clk(clk), .rst_n(rst_n),
    .imem_addr(imem_addr), .imem_rdata(imem_rdata),
    .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_we(dmem_we),
    .dmem_re(dmem_re), .dmem_rdata(dmem_rdata),
    .rvfi_valid(rvfi_valid), .rvfi_pc(rvfi_pc), .rvfi_instr(rvfi_instr),
    .rvfi_illegal(rvfi_illegal), .rvfi_rd_addr(rvfi_rd_addr), .rvfi_rd_we(rvfi_rd_we),
    .rvfi_rd_wdata(rvfi_rd_wdata), .rvfi_mem_wstrb(rvfi_mem_wstrb),
    .rvfi_mem_addr(rvfi_mem_addr), .rvfi_mem_wdata(rvfi_mem_wdata),
    .ev_ctrl_flow(ev_ctrl_flow), .ev_branch(ev_branch),
    .ev_mispredict(ev_mispredict), .ev_load_use(ev_load_use)
  );

  assign is_ram = (dmem_addr[31:16] == 16'h0000);

  ram u_ram (
    .clk(clk),
    .i_addr(imem_addr), .i_rdata(imem_rdata),
    .d_addr(dmem_addr), .d_wdata(dmem_wdata), .d_we(is_ram ? dmem_we : 4'b0000),
    .d_rdata(ram_rdata)
  );

  assign dmem_rdata    = (dmem_addr == CYCLE_ADDR) ? cycle : (is_ram ? ram_rdata : 32'h0);
  assign tohost_valid  = (dmem_addr == TOHOST_ADDR)  && (dmem_we == 4'b1111);
  assign tohost_data   = dmem_wdata;
  assign putchar_valid = (dmem_addr == PUTCHAR_ADDR) && dmem_we[0];
  assign putchar_data  = dmem_wdata[7:0];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) cycle <= 32'h0;
    else        cycle <= cycle + 32'h1;
  end

endmodule : soc_top
