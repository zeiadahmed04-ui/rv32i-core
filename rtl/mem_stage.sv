// ============================================================
// mem_stage.sv — Data memory stage.
// Phase 3: DTLB -> write-through data cache -> dmem.
// ============================================================
module mem_stage import rv32i_pkg::*; #(
    parameter int SETS        = 16,
    parameter int WAYS        = 2,
    parameter int TLB_ENTRIES = 8
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid,
    input  ctrl_t       ctrl,
    input  logic [31:0] alu_result,   // Byte address (virtual)
    input  logic [31:0] store_data,
    input  logic        advance,      // Pipeline moves this cycle
    output logic [31:0] mem_rdata,
    output logic        ready         // Access can complete
);

  logic ideal;  // +IDEAL: bypass TLB and cache (1-cycle memory)
  initial ideal = ($test$plusargs("IDEAL") != 0);

  logic        access, tlb_hit, cache_ready, c_req, c_we;
  logic [31:0] paddr, cache_rdata, c_addr, c_wdata, dmem_rdata;
  logic [1:0]  c_size;

  assign access = valid && (ctrl.mem_read || ctrl.mem_write);

  tlb #(.ENTRIES(TLB_ENTRIES), .ALLOW_REMAP(1'b1)) dtlb_inst (
      .clk         (clk),
      .rst_n       (rst_n),
      .lookup_valid(access && !ideal),
      .vaddr       (alu_result),
      .advance     (advance),
      .tlb_hit     (tlb_hit),
      .paddr       (paddr)
  );

  cache #(.NUM_SETS(SETS), .ASSOC(WAYS)) dcache_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .req_valid     (tlb_hit),
      .req_we        (ctrl.mem_write),
      .req_addr      (paddr),
      .req_wdata     (store_data),
      .req_size      (ctrl.mem_size),
      .advance       (advance),
      .resp_rdata    (cache_rdata),
      .resp_ready    (cache_ready),
      .mem_req_valid (c_req),
      .mem_req_we    (c_we),
      .mem_req_addr  (c_addr),
      .mem_req_wdata (c_wdata),
      .mem_req_size  (c_size),
      .mem_resp_rdata(dmem_rdata),
      .mem_resp_ready(c_req)
  );

  dmem #(.BYTES(65536)) dmem_inst (
      .clk        (clk),
      .addr       (ideal ? alu_result : c_addr),
      .wdata      (ideal ? store_data : c_wdata),
      .we         (ideal ? (valid && ctrl.mem_write) : (c_req && c_we)),
      .size       (ideal ? ctrl.mem_size : c_size),
      .is_unsigned(1'b1),
      .rdata      (dmem_rdata)
  );

  // ---------------- Load alignment / sign extension ----------------
  logic [31:0] word_data, shifted;
  assign word_data = cache_rdata >> {alu_result[1:0], 3'b000};
  assign shifted   = ideal ? dmem_rdata : word_data;

  always_comb begin
    unique case (ctrl.mem_size)
      2'b00:   mem_rdata = ctrl.mem_unsigned ? {24'd0, shifted[7:0]}
                                             : {{24{shifted[7]}},  shifted[7:0]};
      2'b01:   mem_rdata = ctrl.mem_unsigned ? {16'd0, shifted[15:0]}
                                             : {{16{shifted[15]}}, shifted[15:0]};
      default: mem_rdata = shifted;
    endcase
  end

  assign ready = !access || ideal || (tlb_hit && cache_ready);

endmodule : mem_stage
