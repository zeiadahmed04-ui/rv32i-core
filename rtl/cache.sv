// ============================================================
// cache.sv - Phase 3 cache: direct-mapped (ASSOC=1) or 2-way (ASSOC=2)
// ------------------------------------------------------------
// - Blocking, write-through, no-write-allocate, LRU for 2-way.
// - Hit: resp_ready in the same cycle.
// - Read miss: MISS_LATENCY wait cycles, then one word per cycle.
// - Stores never stall (ideal write buffer assumed).
// - BLOCK_SIZE >= 8, NUM_SETS >= 2 (both powers of two).
// - resp_rdata is the aligned word; mem_stage extracts bytes/halves.
// ============================================================
module cache #(
    parameter int NUM_SETS     = 16,
    parameter int BLOCK_SIZE   = 16, // bytes per line
    parameter int ASSOC        = 2,  // 1 or 2
    parameter int MISS_LATENCY = 10
) (
    input  logic        clk,
    input  logic        rst_n,

    // CPU side
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,
    input  logic        advance,      // Pipeline moves this cycle
    output logic [31:0] resp_rdata,
    output logic        resp_ready,

    // Backing memory
    output logic        mem_req_valid,
    output logic        mem_req_we,
    output logic [31:0] mem_req_addr,
    output logic [31:0] mem_req_wdata,
    output logic [1:0]  mem_req_size,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready
);

  localparam int WORDS  = BLOCK_SIZE / 4;
  localparam int OFF_W  = $clog2(BLOCK_SIZE);
  localparam int SET_W  = $clog2(NUM_SETS);
  localparam int TAG_W  = 32 - OFF_W - SET_W;
  localparam int WORD_W = $clog2(WORDS);

  logic              valid_q [NUM_SETS][ASSOC];
  logic [TAG_W-1:0]  tag_q   [NUM_SETS][ASSOC];
  logic [31:0]       data_q  [NUM_SETS][ASSOC][WORDS];
  logic              lru_q   [NUM_SETS];        // Way to replace next

  // ---------------- Lookup ----------------
  logic [SET_W-1:0]  set;
  logic [TAG_W-1:0]  tag;
  logic [WORD_W-1:0] word;
  logic              hit, hit_way;

  assign set  = req_addr[OFF_W +: SET_W];
  assign tag  = req_addr[31 -: TAG_W];
  assign word = req_addr[2 +: WORD_W];

  always_comb begin
    hit     = 1'b0;
    hit_way = 1'b0;
    for (int w = 0; w < ASSOC; w++) begin
      if (valid_q[set][w] && tag_q[set][w] == tag) begin
        hit     = 1'b1;
        hit_way = (w != 0);
      end
    end
  end

  // ---------------- Refill state ----------------
  logic              busy_q;
  logic [31:0]       line_q;      // Line address being / last refilled
  logic              way_q;
  logic [WORD_W-1:0] cnt_q;
  int                wait_q;
  logic              missed_q;    // Current access already counted as a miss

  logic [SET_W-1:0]  fill_set;
  logic              victim;

  assign fill_set = line_q[OFF_W +: SET_W];

  always_comb begin
    if (ASSOC == 1)            victim = 1'b0;
    else if (!valid_q[set][0]) victim = 1'b0;
    else if (!valid_q[set][ASSOC-1]) victim = 1'b1;
    else                       victim = lru_q[set];
  end

  assign resp_ready = !req_valid || (!busy_q && (req_we || hit));
  assign resp_rdata = data_q[set][hit_way][word];

  assign mem_req_valid = busy_q ? (wait_q == 0) : (req_valid && req_we && advance);
  assign mem_req_we    = !busy_q && req_we;
  assign mem_req_addr  = busy_q ? (line_q | (32'(cnt_q) << 2)) : req_addr;
  assign mem_req_wdata = req_wdata;
  assign mem_req_size  = busy_q ? 2'b10 : req_size;

  // ---------------- Performance counters ----------------
  int n_hit, n_miss;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      busy_q   <= 1'b0;
      missed_q <= 1'b0;
      line_q   <= '0;
      way_q    <= 1'b0;
      cnt_q    <= '0;
      wait_q   <= 0;
      n_hit    <= 0;
      n_miss   <= 0;
      for (int s = 0; s < NUM_SETS; s++) begin
        lru_q[s] <= 1'b0;
        for (int w = 0; w < ASSOC; w++) valid_q[s][w] <= 1'b0;
      end
    end else begin
      // Completed access
      if (req_valid && resp_ready && advance) begin
        missed_q <= 1'b0;
        if (hit) lru_q[set] <= !hit_way;
        if (!(missed_q && line_q[31:OFF_W] == req_addr[31:OFF_W])) begin
          if (hit) n_hit  <= n_hit + 1;
          else     n_miss <= n_miss + 1;   // Store miss (not allocated)
        end
      end

      if (!busy_q) begin
        if (req_valid && !req_we && !hit) begin
          busy_q   <= 1'b1;
          missed_q <= 1'b1;
          n_miss   <= n_miss + 1;
          line_q   <= {req_addr[31:OFF_W], {OFF_W{1'b0}}};
          way_q    <= victim;
          cnt_q    <= '0;
          wait_q   <= MISS_LATENCY;
          valid_q[set][victim] <= 1'b0;
        end
      end else if (wait_q != 0) begin
        wait_q <= wait_q - 1;
      end else if (mem_resp_ready) begin
        cnt_q <= cnt_q + 1'b1;
        if (cnt_q == WORD_W'(WORDS - 1)) begin
          busy_q                   <= 1'b0;
          valid_q[fill_set][way_q] <= 1'b1;
          lru_q[fill_set]          <= !way_q;
        end
      end
    end
  end

  // Tag and data arrays (guarded by valid_q)
  always_ff @(posedge clk) begin
    if (busy_q && wait_q == 0 && mem_resp_ready) begin
      data_q[fill_set][way_q][cnt_q] <= mem_resp_rdata;
      tag_q[fill_set][way_q]         <= line_q[31 -: TAG_W];
    end else if (!busy_q && req_valid && req_we && hit && advance) begin
      unique case (req_size)   // Write-through: keep the cached copy current
        2'b00:   data_q[set][hit_way][word][8*req_addr[1:0] +: 8] <= req_wdata[7:0];
        2'b01:   data_q[set][hit_way][word][16*req_addr[1]  +: 16] <= req_wdata[15:0];
        default: data_q[set][hit_way][word] <= req_wdata;
      endcase
    end
  end

endmodule : cache
