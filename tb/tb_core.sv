// ============================================================
// tb_core.sv — Verilator 5+ self-checking testbench harness.
//
// Loads a .hex program into instruction memory, dumps waveforms
// to dump.vcd, writes retirement traces to retire_log.txt, and
// halts cleanly when EBREAK retires (or after MAX_CYCLES).
//
// Log format (matches sw/golden_model.py):
//   <pc_hex> R <rd_dec> <wdata_hex>          (reg writes, rd != 0)
//   <pc_hex> M <addr_hex> <data_hex> <size>  (stores)
// ============================================================
`timescale 1ns/1ps

module tb_core #(
    // Override with: make ... DC_WAYS=1 DC_SETS=32 TLB_ENTRIES=4
    parameter int IC_SETS = 16, parameter int IC_WAYS = 2,
    parameter int DC_SETS = 16, parameter int DC_WAYS = 2,
    parameter int TLB_ENTRIES = 8
);

  logic clk   = 1'b0;
  logic rst_n = 1'b0;

  core_top #(
      .IC_SETS(IC_SETS), .IC_WAYS(IC_WAYS),
      .DC_SETS(DC_SETS), .DC_WAYS(DC_WAYS),
      .TLB_ENTRIES(TLB_ENTRIES)
  ) dut (
      .clk  (clk),
      .rst_n(rst_n)
  );

  always #5 clk <= ~clk;

  integer trace_fd;
  string  program_hex;
  int     max_cycles;
  int     cycle_count = 0;

  initial begin
    if (!$value$plusargs("PROGRAM=%s", program_hex))
      program_hex = "tb/programs/sample_hazards.hex";
    if (!$value$plusargs("MAX_CYCLES=%d", max_cycles))
      max_cycles = 100000;

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_core);

    $readmemh(program_hex, dut.if_stage_inst.imem_inst.mem);

    trace_fd = $fopen("retire_log.txt", "w");
    if (trace_fd == 0) begin
      $fatal(1, "ERROR: could not open retire_log.txt for writing");
    end

    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    while (cycle_count < max_cycles) begin
      @(posedge clk);
      cycle_count++;
    end

    $fclose(trace_fd);
    $display("tb_core: reached MAX_CYCLES (%0d) on %s", max_cycles, program_hex);
    $finish;
  end

  // ---------------- Performance counters ----------------
  int n_retired;
  int n_ctrl;     // Branches + jumps resolved in EX
  int n_mispred;

  logic ebreak_ahead;
  assign ebreak_ahead = dut.exmem_ctrl_q.is_ebreak || dut.memwb_ctrl_q.is_ebreak;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      n_retired <= 0;
      n_ctrl    <= 0;
      n_mispred <= 0;
    end else begin
      if (dut.memwb_valid_q && dut.pipe_advance) n_retired <= n_retired + 1;
      // Skip anything behind an EBREAK: it never retires
      if (dut.bp_update_en && !ebreak_ahead) begin
        n_ctrl <= n_ctrl + 1;
        if (dut.mispredict_ex) n_mispred <= n_mispred + 1;
      end
    end
  end

  function automatic real pct(int hit, int miss);
    return (hit + miss == 0) ? 0.0 : 100.0 * real'(hit) / real'(hit + miss);
  endfunction

  task automatic report(string name, int hit, int miss);
    $display("mem: %-6s hits=%0d misses=%0d hit_rate=%0.1f%%", name, hit, miss, pct(hit, miss));
  endtask

  final begin
    report("icache", dut.if_stage_inst.icache_inst.n_hit,   dut.if_stage_inst.icache_inst.n_miss);
    report("dcache", dut.mem_stage_inst.dcache_inst.n_hit,  dut.mem_stage_inst.dcache_inst.n_miss);
    report("itlb",   dut.if_stage_inst.itlb_inst.n_hit,     dut.if_stage_inst.itlb_inst.n_miss);
    report("dtlb",   dut.mem_stage_inst.dtlb_inst.n_hit,    dut.mem_stage_inst.dtlb_inst.n_miss);
    $display("perf: cycles=%0d retired=%0d CPI=%0.3f",
             cycle_count, n_retired, real'(cycle_count) / real'(n_retired));
    $display("perf: branches+jumps=%0d mispredicted=%0d rate=%0.1f%%",
             n_ctrl, n_mispred,
             (n_ctrl == 0) ? 0.0 : 100.0 * real'(n_mispred) / real'(n_ctrl));
  end

  logic [31:0] retire_pc;
  assign retire_pc = dut.memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // Held in reset: no trace logging
    end else if (dut.memwb_valid_q && dut.pipe_advance) begin
      if (dut.memwb_ctrl_q.is_ebreak) begin
        $fclose(trace_fd);
        $display("tb_core: EBREAK retired at PC=0x%08h after %0d cycles (%s)",
                 retire_pc, cycle_count, program_hex);
        $finish;
      end else if (dut.memwb_ctrl_q.reg_write && (dut.memwb_rd_addr_q != 5'd0)) begin
        $fdisplay(trace_fd, "%08h R %0d %08h",
                  retire_pc, dut.memwb_rd_addr_q, dut.memwb_wb_data_q);
      end else if (dut.memwb_ctrl_q.mem_write) begin
        $fdisplay(trace_fd, "%08h M %08h %08h %0d",
                  retire_pc, dut.memwb_store_addr_q, dut.memwb_store_data_q,
                  dut.memwb_ctrl_q.mem_size);
      end
    end
  end

endmodule : tb_core
