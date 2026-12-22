// ============================================================
// if_stage.sv — Program counter + instruction fetch.
// ============================================================
module if_stage #(
    parameter int SETS        = 16,
    parameter int WAYS        = 2,
    parameter int TLB_ENTRIES = 8
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        stall,          // Hold PC (from hazard_unit)
    input  logic        pc_sel_jump,    // 1 = redirect PC (from EX)
    input  logic [31:0] pc_jump_target,
    output logic [31:0] pc_out,
    output logic [31:0] instr_out,
    input  logic        pred_taken,     // From branch predictor
    input  logic [31:0] pred_target,
    input  logic        advance,        // Pipeline moves this cycle
    output logic        ready           // Instruction available
);

  logic [31:0] pc_q, pc_d;

  // ---------------- ITLB -> I-cache -> imem ----------------
  logic        ideal;  // +IDEAL: bypass TLB and cache (1-cycle memory)
  initial ideal = ($test$plusargs("IDEAL") != 0);

  logic        tlb_hit, cache_ready, mem_req;
  logic [31:0] paddr, cache_rdata, mem_addr, mem_rdata;

  tlb #(.ENTRIES(TLB_ENTRIES)) itlb_inst (
      .clk         (clk),
      .rst_n       (rst_n),
      .lookup_valid(rst_n && !ideal),
      .vaddr       (pc_q),
      .advance     (advance),
      .tlb_hit     (tlb_hit),
      .paddr       (paddr)
  );

  /* verilator lint_off PINCONNECTEMPTY */
  cache #(.NUM_SETS(SETS), .ASSOC(WAYS)) icache_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .req_valid     (tlb_hit),
      .req_we        (1'b0),
      .req_addr      (paddr),
      .req_wdata     (32'd0),
      .req_size      (2'b10),
      .advance       (advance),
      .resp_rdata    (cache_rdata),
      .resp_ready    (cache_ready),
      .mem_req_valid (mem_req),
      .mem_req_we    (),
      .mem_req_addr  (mem_addr),
      .mem_req_wdata (),
      .mem_req_size  (),
      .mem_resp_rdata(mem_rdata),
      .mem_resp_ready(mem_req)
  );
  /* verilator lint_on PINCONNECTEMPTY */

  imem #(.DEPTH(4096)) imem_inst (
      .addr (ideal ? pc_q : mem_addr),
      .rdata(mem_rdata)
  );

  assign ready = ideal || (tlb_hit && cache_ready);

  always_comb begin
    if (pc_sel_jump)     pc_d = pc_jump_target;
    else if (pred_taken) pc_d = pred_target;
    else                 pc_d = pc_q + 32'd4;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)           pc_q <= 32'd0;
    else if (pc_sel_jump) pc_q <= pc_jump_target; // Redirect overrides stall
    else if (!stall)      pc_q <= pc_d;
  end

  assign pc_out    = pc_q;
  assign instr_out = ideal ? mem_rdata : cache_rdata;

endmodule : if_stage
