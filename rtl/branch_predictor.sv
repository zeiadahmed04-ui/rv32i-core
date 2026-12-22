// ============================================================
// branch_predictor.sv - 2-bit BHT + direct-mapped BTB
// ------------------------------------------------------------
// BHT: one 2-bit saturating counter per entry.
//      00 strong NT, 01 weak NT, 10 weak T, 11 strong T
// BTB: valid bit, tag and target of the last taken branch/jump.
// Fetch predicts taken only if the BTB hits AND counter[1] = 1.
// Run the simulation with +STATIC to force "always not-taken".
// ============================================================
module branch_predictor #(
    parameter int ENTRIES = 64
) (
    input  logic        clk,
    input  logic        rst_n,

    // Fetch-stage prediction query
    input  logic [31:0] fetch_pc,
    output logic        pred_taken,
    output logic [31:0] pred_target,

    // Execute-stage resolution update
    input  logic        update_en,
    input  logic [31:0] update_pc,
    input  logic        update_is_jump,  // JAL / JALR: always taken
    input  logic        update_taken,
    input  logic [31:0] update_target
);

  localparam int IDX_W = $clog2(ENTRIES);
  localparam int TAG_W = 32 - IDX_W - 2;

  logic [ENTRIES-1:0][1:0] bht_q;
  logic [ENTRIES-1:0]      btb_valid_q;
  logic [TAG_W-1:0]        btb_tag_q    [ENTRIES];
  logic [31:0]             btb_target_q [ENTRIES];

  logic static_mode;  // Simulation-only switch for the CPI comparison
  initial static_mode = ($test$plusargs("STATIC") != 0);

  // ---------------- Lookup (fetch stage) ----------------
  logic [IDX_W-1:0] rd_idx;
  logic             btb_hit;

  assign rd_idx  = fetch_pc[IDX_W+1:2];
  assign btb_hit = btb_valid_q[rd_idx] &&
                   (btb_tag_q[rd_idx] == fetch_pc[31:IDX_W+2]);

  assign pred_taken  = !static_mode && btb_hit && bht_q[rd_idx][1];
  assign pred_target = btb_target_q[rd_idx];

  // ---------------- Update (execute stage) --------------
  logic [IDX_W-1:0] wr_idx;
  assign wr_idx = update_pc[IDX_W+1:2];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      bht_q       <= {ENTRIES{2'b01}};  // Weakly not-taken
      btb_valid_q <= '0;
    end else if (update_en) begin
      if (update_is_jump)
        bht_q[wr_idx] <= 2'b11;
      else if (update_taken && bht_q[wr_idx] != 2'b11)
        bht_q[wr_idx] <= bht_q[wr_idx] + 2'd1;
      else if (!update_taken && bht_q[wr_idx] != 2'b00)
        bht_q[wr_idx] <= bht_q[wr_idx] - 2'd1;

      if (update_taken) btb_valid_q[wr_idx] <= 1'b1;
    end
  end

  // Tag and target need no reset: btb_valid_q guards them
  always_ff @(posedge clk) begin
    if (update_en && update_taken) begin
      btb_tag_q[wr_idx]    <= update_pc[31:IDX_W+2];
      btb_target_q[wr_idx] <= update_target;
    end
  end

endmodule : branch_predictor
