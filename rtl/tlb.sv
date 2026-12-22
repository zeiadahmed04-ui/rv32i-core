// ============================================================
// tlb.sv - Phase 3 fully-associative TLB + single-level page walk
// ------------------------------------------------------------
// - ENTRIES entries, FIFO replacement.
// - Hit: translation in the same cycle.
// - Miss: walker takes WALK_LATENCY cycles, reads one PTE and refills.
// - Page table: 1024 PPNs modelled here, identity-mapped
//   (VPNs above that are identity too). No page faults/permissions.
// - +REMAP maps data VPN n -> PPN n^1 to show translation is really used
//   (program results must not change).
// ============================================================
module tlb #(
    parameter int ENTRIES      = 8,
    parameter int PAGE_BITS    = 12,  // 4 KB pages
    parameter int WALK_LATENCY = 10,
    parameter bit ALLOW_REMAP  = 1'b0   // Set on the data TLB only
) (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        lookup_valid,
    input  logic [31:0] vaddr,
    input  logic        advance,      // Pipeline moves this cycle
    output logic        tlb_hit,
    output logic [31:0] paddr
);

  localparam int VPN_W    = 32 - PAGE_BITS;
  localparam int PT_IDX_W = 10;
  localparam int IDX_W    = $clog2(ENTRIES);

  logic [VPN_W-1:0] page_table [0:(1<<PT_IDX_W)-1];

  initial begin
    for (int i = 0; i < (1 << PT_IDX_W); i++)
      page_table[i] = VPN_W'(i) ^ VPN_W'(ALLOW_REMAP && ($test$plusargs("REMAP") != 0));
  end

  logic [ENTRIES-1:0] valid_q;
  logic [VPN_W-1:0]   vpn_q [ENTRIES];
  logic [VPN_W-1:0]   ppn_q [ENTRIES];

  logic [VPN_W-1:0] vpn, ppn;
  logic             match;

  assign vpn = vaddr[31:PAGE_BITS];

  always_comb begin
    match = 1'b0;
    ppn   = '0;
    for (int i = 0; i < ENTRIES; i++) begin
      if (valid_q[i] && vpn_q[i] == vpn) begin
        match = 1'b1;
        ppn   = ppn_q[i];
      end
    end
  end

  assign tlb_hit = lookup_valid && match;
  assign paddr   = {ppn, vaddr[PAGE_BITS-1:0]};

  // ---------------- Page walker ----------------
  logic             walking_q, missed_q;
  logic [VPN_W-1:0] walk_vpn_q, walk_ppn;
  logic [IDX_W-1:0] fifo_q;
  int               wait_q;
  int               n_hit, n_miss;

  assign walk_ppn = ((walk_vpn_q >> PT_IDX_W) == '0)
                    ? page_table[walk_vpn_q[PT_IDX_W-1:0]] : walk_vpn_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      valid_q    <= '0;
      walking_q  <= 1'b0;
      missed_q   <= 1'b0;
      walk_vpn_q <= '0;
      fifo_q     <= '0;
      wait_q     <= 0;
      n_hit      <= 0;
      n_miss     <= 0;
    end else begin
      if (tlb_hit && advance) begin
        missed_q <= 1'b0;
        if (!(missed_q && walk_vpn_q == vpn)) n_hit <= n_hit + 1;
      end

      if (!walking_q) begin
        if (lookup_valid && !match) begin
          walking_q  <= 1'b1;
          missed_q   <= 1'b1;
          walk_vpn_q <= vpn;
          wait_q     <= WALK_LATENCY;
          n_miss     <= n_miss + 1;
        end
      end else if (wait_q > 1) begin
        wait_q <= wait_q - 1;
      end else begin
        walking_q       <= 1'b0;
        valid_q[fifo_q] <= 1'b1;
        vpn_q[fifo_q]   <= walk_vpn_q;
        ppn_q[fifo_q]   <= walk_ppn;
        fifo_q          <= (fifo_q == IDX_W'(ENTRIES - 1)) ? '0 : fifo_q + 1'b1;
      end
    end
  end

endmodule : tlb
