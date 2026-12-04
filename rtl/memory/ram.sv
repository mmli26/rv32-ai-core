// Unified RAM: one combinational instruction read port, one data port with
// combinational read and synchronous byte-enabled write. Word-addressed internally.
// Contents are loaded from the file given by +program=<file.hex> (one 32-bit word per line).

module ram #(
  parameter int WORDS = 16384   // 64 KiB
) (
  input  logic        clk,
  input  logic [31:0] i_addr,
  output logic [31:0] i_rdata,
  input  logic [31:0] d_addr,
  input  logic [31:0] d_wdata,
  input  logic [3:0]  d_we,
  output logic [31:0] d_rdata
);

  localparam int AW = $clog2(WORDS);
  logic [31:0] mem [WORDS];

  logic [AW-1:0] iw, dw;
  assign iw = i_addr[AW+1:2];
  assign dw = d_addr[AW+1:2];

  assign i_rdata = mem[iw];
  assign d_rdata = mem[dw];

  always_ff @(posedge clk) begin
    for (int b = 0; b < 4; b++)
      if (d_we[b]) mem[dw][8*b +: 8] <= d_wdata[8*b +: 8];
  end

`ifndef SYNTHESIS
  initial begin
    string path;
    for (int i = 0; i < WORDS; i++) mem[i] = 32'h0;
    if ($value$plusargs("program=%s", path)) $readmemh(path, mem);
    else $display("ram: no +program=<hex> given; memory is zero");
  end
`endif

endmodule : ram
