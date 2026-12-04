// Branch Predictor: 64-entry BHT of 2-bit saturating counters + 64-entry direct-mapped BTB.
// Looked up with the fetch PC; trained from the EX stage when a control-flow
// instruction resolves. A prediction of "taken" needs both a BTB hit (to know the
// target) and a counter in a taken state.

import riscv_pkg::*;

module branch_predictor #(
  parameter int ENTRIES = 64
) (
  input  logic        clk,
  input  logic        rst_n,

  // Prediction (IF stage)
  input  logic [31:0] pc_if,
  output logic        pred_taken,
  output logic [31:0] pred_target,

  // Training (EX stage)
  input  logic        train_valid,
  input  logic [31:0] train_pc,
  input  logic        train_taken,
  input  logic [31:0] train_target
);

  localparam int IDX_W = $clog2(ENTRIES);
  localparam int TAG_W = 32 - IDX_W - 2;

  logic [1:0]       bht        [ENTRIES];
  logic             btb_valid  [ENTRIES];
  logic [TAG_W-1:0] btb_tag    [ENTRIES];
  logic [31:0]      btb_target [ENTRIES];

  logic [IDX_W-1:0] p_idx, t_idx;
  logic [TAG_W-1:0] p_tag, t_tag;

  assign p_idx = pc_if[IDX_W+1:2];
  assign p_tag = pc_if[31:IDX_W+2];
  assign t_idx = train_pc[IDX_W+1:2];
  assign t_tag = train_pc[31:IDX_W+2];

  logic btb_hit;
  assign btb_hit     = btb_valid[p_idx] && (btb_tag[p_idx] == p_tag);
`ifdef NO_BPRED
  // Baseline for measurement: static predict-not-taken.
  assign pred_taken  = 1'b0;
`else
  assign pred_taken  = btb_hit && bht[p_idx][1];
`endif
  assign pred_target = btb_target[p_idx];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        bht[i]        <= 2'b01;  // weakly not-taken
        btb_valid[i]  <= 1'b0;
        btb_tag[i]    <= '0;
        btb_target[i] <= '0;
      end
    end else if (train_valid) begin
      if (train_taken && bht[t_idx] != 2'b11)       bht[t_idx] <= bht[t_idx] + 2'b01;
      else if (!train_taken && bht[t_idx] != 2'b00) bht[t_idx] <= bht[t_idx] - 2'b01;

      if (train_taken) begin
        btb_valid[t_idx]  <= 1'b1;
        btb_tag[t_idx]    <= t_tag;
        btb_target[t_idx] <= train_target;
      end
    end
  end

endmodule : branch_predictor
