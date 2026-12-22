// ============================================================
// core_top.sv — 5-stage in-order RV32I pipeline top level.
//
// Retirement is observed by tb/tb_core.sv via hierarchical
// references into the MEM/WB registers (memwb_*_q). Do not
// rename those signals without updating tb/tb_core.sv.
// ============================================================
module core_top import rv32i_pkg::*; #(
    parameter logic [31:0] TRAP_VECTOR = 32'h0000_0100, // Exception handler PC
    parameter int IC_SETS     = 16,  // Phase 3 memory hierarchy
    parameter int IC_WAYS     = 2,
    parameter int DC_SETS     = 16,
    parameter int DC_WAYS     = 2,
    parameter int TLB_ENTRIES = 8
) (
    input logic clk,
    input logic rst_n
);

  // ========= Phase 3: global memory stall =========
  // A TLB/cache miss in IF or MEM freezes the whole pipeline.
  logic if_ready, mem_ready, pipe_advance;
  assign pipe_advance = if_ready && mem_ready;

  // ================= IF =================
  logic [31:0] if_pc, if_instr;
  logic        stall_if, stall_id, bubble_ex;
  logic        jump_taken_ex;
  logic [31:0] jump_target_ex;
  logic        exception_ex;       // Instruction in EX raises an exception
  logic        redirect_ex;        // Misprediction or exception
  logic        mispredict_ex;      // Fetch followed the wrong path
  logic        if_pred_taken;
  logic [31:0] if_pred_target;
  logic [31:0] redirect_target_ex;

  if_stage #(.SETS(IC_SETS), .WAYS(IC_WAYS), .TLB_ENTRIES(TLB_ENTRIES)) if_stage_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .stall         (stall_if || !pipe_advance),
      .pc_sel_jump   (redirect_ex && pipe_advance),
      .pc_jump_target(redirect_target_ex),
      .pc_out        (if_pc),
      .instr_out     (if_instr),
      .pred_taken    (if_pred_taken),
      .pred_target   (if_pred_target),
      .advance       (pipe_advance),
      .ready         (if_ready)
  );

  // ============== Branch predictor ==============
  logic        bp_update_en;
  logic [31:0] idex_pc_q;

  branch_predictor branch_predictor_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .fetch_pc      (if_pc),
      .pred_taken    (if_pred_taken),
      .pred_target   (if_pred_target),
      .update_en     (bp_update_en),
      .update_pc     (idex_pc_q),
      .update_is_jump(idex_ctrl_q.is_jump),
      .update_taken  (jump_taken_ex),
      .update_target (jump_target_ex)
  );

  // ============== IF/ID register ==============
  logic        ifid_valid_q;
  logic [31:0] ifid_pc_q, ifid_instr_q;
  logic        ifid_pred_taken_q;
  logic [31:0] ifid_pred_target_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_valid_q <= 1'b0;
      ifid_pc_q    <= 32'd0;
      ifid_instr_q <= 32'h0000_0013; // NOP
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (pipe_advance && redirect_ex) begin
      ifid_valid_q <= 1'b0;
      ifid_pc_q    <= 32'd0;
      ifid_instr_q <= 32'h0000_0013;
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (pipe_advance && !stall_id) begin
      ifid_valid_q <= 1'b1;
      ifid_pc_q    <= if_pc;
      ifid_instr_q <= if_instr;
      ifid_pred_taken_q  <= if_pred_taken;
      ifid_pred_target_q <= if_pred_target;
    end
  end

  // ================= ID =================
  logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
  logic [31:0] id_rs1_data, id_rs2_data, id_imm;
  ctrl_t       id_ctrl;

  logic [4:0]  wb_rd_addr;
  logic [31:0] wb_rd_data;
  logic        wb_rd_we;

  id_stage id_stage_inst (
      .clk       (clk),
      .instr     (ifid_instr_q),
      .wb_rd_addr(wb_rd_addr),
      .wb_rd_data(wb_rd_data),
      .wb_rd_we  (wb_rd_we),
      .rs1_addr  (id_rs1_addr),
      .rs2_addr  (id_rs2_addr),
      .rd_addr   (id_rd_addr),
      .rs1_data  (id_rs1_data),
      .rs2_data  (id_rs2_data),
      .imm       (id_imm),
      .ctrl      (id_ctrl)
  );

  // ============== ID/EX register ==============
  logic        idex_valid_q;
  logic        idex_pred_taken_q;
  logic [31:0] idex_pred_target_q;
  logic [31:0] idex_rs1_q, idex_rs2_q, idex_imm_q;
  logic [4:0]  idex_rs1_addr_q, idex_rs2_addr_q, idex_rd_addr_q;
  ctrl_t       idex_ctrl_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idex_valid_q    <= 1'b0;
      idex_ctrl_q     <= '0;
      idex_pc_q       <= 32'd0;
      idex_rs1_q      <= 32'd0;
      idex_rs2_q      <= 32'd0;
      idex_imm_q      <= 32'd0;
      idex_rs1_addr_q <= 5'd0;
      idex_rs2_addr_q <= 5'd0;
      idex_rd_addr_q  <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (pipe_advance && (redirect_ex || bubble_ex)) begin
      idex_valid_q    <= 1'b0;
      idex_ctrl_q     <= '0;
      idex_pc_q       <= 32'd0;
      idex_rs1_q      <= 32'd0;
      idex_rs2_q      <= 32'd0;
      idex_imm_q      <= 32'd0;
      idex_rs1_addr_q <= 5'd0;
      idex_rs2_addr_q <= 5'd0;
      idex_rd_addr_q  <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (pipe_advance) begin
      idex_valid_q    <= ifid_valid_q;
      idex_ctrl_q     <= ifid_valid_q ? id_ctrl : '0;
      idex_pc_q       <= ifid_pc_q;
      idex_rs1_q      <= id_rs1_data;
      idex_rs2_q      <= id_rs2_data;
      idex_imm_q      <= id_imm;
      idex_rs1_addr_q <= id_rs1_addr;
      idex_rs2_addr_q <= id_rs2_addr;
      idex_rd_addr_q  <= id_rd_addr;
      idex_pred_taken_q  <= ifid_pred_taken_q;
      idex_pred_target_q <= ifid_pred_target_q;
    end
  end

  // ================= EX =================
  logic [31:0] ex_alu_result, ex_store_data;
  logic [1:0]  fwd_a_sel, fwd_b_sel;
  logic [31:0] exmem_alu_result_q, exmem_pc4_q, exmem_fwd_data, memwb_wb_data_q;
  ctrl_t       exmem_ctrl_q;

  // Forward PC+4 for JAL/JALR, otherwise ALU result
  assign exmem_fwd_data = (exmem_ctrl_q.wb_sel == WB_PC4) ? exmem_pc4_q : exmem_alu_result_q;

  ex_stage ex_stage_inst (
      .ctrl          (idex_ctrl_q),
      .pc            (idex_pc_q),
      .rs1_data      (idex_rs1_q),
      .rs2_data      (idex_rs2_q),
      .imm           (idex_imm_q),
      .fwd_a_sel     (fwd_a_sel),
      .fwd_b_sel     (fwd_b_sel),
      .fwd_exmem_data(exmem_fwd_data),
      .fwd_memwb_data(memwb_wb_data_q),
      .alu_result    (ex_alu_result),
      .store_data    (ex_store_data),
      .jump_target   (jump_target_ex),
      .jump_taken    (jump_taken_ex)
  );

  // ============ Exceptions (taken in EX) ============
  // All causes are known by EX. Older instructions (in MEM and WB)
  // complete; the faulting one and all younger ones are squashed.
  logic misaligned;

  assign misaligned = (idex_ctrl_q.mem_read || idex_ctrl_q.mem_write) &&
                      (((idex_ctrl_q.mem_size == 2'b01) && ex_alu_result[0]) ||
                       ((idex_ctrl_q.mem_size == 2'b10) && (ex_alu_result[1:0] != 2'b00)));

  assign exception_ex = idex_valid_q &&
                        (idex_ctrl_q.illegal || idex_ctrl_q.is_ecall || misaligned);

  // ========== Branch resolution (in EX) ==========
  // Wrong if the direction differs, or taken to a different target
  assign mispredict_ex = idex_valid_q &&
                         ((jump_taken_ex != idex_pred_taken_q) ||
                          (jump_taken_ex && (jump_target_ex != idex_pred_target_q)));

  assign bp_update_en = idex_valid_q && pipe_advance &&
                        (idex_ctrl_q.is_branch || idex_ctrl_q.is_jump);

  assign redirect_ex        = exception_ex || mispredict_ex;
  assign redirect_target_ex = exception_ex  ? TRAP_VECTOR    :
                              jump_taken_ex ? jump_target_ex : (idex_pc_q + 32'd4);

  // Trap record for waveforms (same numbering as RISC-V mcause / mepc)
  logic [31:0] trap_pc_q, trap_cause_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      trap_pc_q    <= 32'd0;
      trap_cause_q <= 32'd0;
    end else if (exception_ex && pipe_advance) begin
      trap_pc_q <= idex_pc_q;
      if (idex_ctrl_q.illegal)       trap_cause_q <= 32'd2;   // Illegal instruction
      else if (idex_ctrl_q.is_ecall) trap_cause_q <= 32'd11;  // ECALL
      else if (idex_ctrl_q.mem_read) trap_cause_q <= 32'd4;   // Load misaligned
      else                           trap_cause_q <= 32'd6;   // Store misaligned
    end
  end

  // ============== EX/MEM register ==============
  logic        exmem_valid_q;
  logic [31:0] exmem_store_data_q;
  logic [4:0]  exmem_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (pipe_advance) begin
      exmem_valid_q      <= idex_valid_q && !exception_ex;
      exmem_ctrl_q       <= exception_ex ? '0 : idex_ctrl_q;
      exmem_alu_result_q <= ex_alu_result;
      exmem_store_data_q <= ex_store_data;
      exmem_pc4_q        <= idex_pc_q + 32'd4;
      exmem_rd_addr_q    <= idex_rd_addr_q;
    end
  end

  // ================= MEM =================
  logic [31:0] mem_rdata;

  mem_stage #(.SETS(DC_SETS), .WAYS(DC_WAYS), .TLB_ENTRIES(TLB_ENTRIES)) mem_stage_inst (
      .clk       (clk),
      .rst_n     (rst_n),
      .advance   (pipe_advance),
      .ready     (mem_ready),
      .valid     (exmem_valid_q),
      .ctrl      (exmem_ctrl_q),
      .alu_result(exmem_alu_result_q),
      .store_data(exmem_store_data_q),
      .mem_rdata (mem_rdata)
  );

  // ============== MEM/WB register ==============
  logic        memwb_valid_q;
  ctrl_t       memwb_ctrl_q;
  logic [31:0] memwb_alu_result_q, memwb_mem_rdata_q, memwb_pc4_q;
  logic [31:0] memwb_store_addr_q, memwb_store_data_q;
  logic [4:0]  memwb_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
    end else if (pipe_advance) begin
      memwb_valid_q       <= exmem_valid_q;
      memwb_ctrl_q        <= exmem_ctrl_q;
      memwb_alu_result_q  <= exmem_alu_result_q;
      memwb_mem_rdata_q   <= mem_rdata;
      memwb_pc4_q         <= exmem_pc4_q;
      memwb_rd_addr_q     <= exmem_rd_addr_q;
      memwb_store_addr_q  <= exmem_alu_result_q;
      memwb_store_data_q  <= exmem_store_data_q;
    end
  end

  // ================= WB =================
  wb_stage wb_stage_inst (
      .ctrl      (memwb_ctrl_q),
      .alu_result(memwb_alu_result_q),
      .mem_rdata (memwb_mem_rdata_q),
      .pc_plus4  (memwb_pc4_q),
      .wb_data   (memwb_wb_data_q)
  );

  assign wb_rd_addr = memwb_rd_addr_q;
  assign wb_rd_data = memwb_wb_data_q;
  assign wb_rd_we   = memwb_valid_q && memwb_ctrl_q.reg_write;

  // ================= Hazard Unit =================
  hazard_unit hazard_unit_inst (
      .id_rs1_addr    (id_rs1_addr),
      .id_rs2_addr    (id_rs2_addr),
      .idex_rs1_addr  (idex_rs1_addr_q),
      .idex_rs2_addr  (idex_rs2_addr_q),
      .idex_rd_addr   (idex_rd_addr_q),
      .idex_mem_read  (idex_valid_q && idex_ctrl_q.mem_read),
      .exmem_rd_addr  (exmem_rd_addr_q),
      .exmem_reg_write(exmem_valid_q && exmem_ctrl_q.reg_write),
      .memwb_rd_addr  (memwb_rd_addr_q),
      .memwb_reg_write(memwb_valid_q && memwb_ctrl_q.reg_write),
      .fwd_a_sel      (fwd_a_sel),
      .fwd_b_sel      (fwd_b_sel),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .bubble_ex      (bubble_ex)
  );


`ifndef SYNTHESIS
  // "disable iff (!rst_n)" samples the async reset; this is intentional
  /* verilator lint_off SYNCASYNCNET */
  // ============================================================
  // BONUS: pipeline invariants (checked on every run, --assert)
  // ============================================================
  localparam int REDIRECT_BOUND = 100;  // cycles, includes worst-case TLB + cache misses

  // Shadow sequence number that travels with each fetched instruction
  int sv_seq, sv_ifid, sv_idex, sv_exmem, sv_memwb, sv_last_ret;
  int sv_exc_cycles;
  logic sv_exc_pending, sv_frozen;
  logic [31:0] sv_snap_q [5];
  logic [31:0] sv_snap   [5];

  always_comb begin
    sv_snap[0] = if_pc;
    sv_snap[1] = ifid_pc_q;
    sv_snap[2] = idex_pc_q;
    sv_snap[3] = exmem_alu_result_q;
    sv_snap[4] = {24'd0, ifid_valid_q, idex_valid_q, exmem_valid_q, memwb_valid_q,
                  exmem_ctrl_q.reg_write, exmem_ctrl_q.mem_write,
                  memwb_ctrl_q.reg_write, memwb_ctrl_q.mem_write};
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sv_seq <= 1; sv_ifid <= 0; sv_idex <= 0; sv_exmem <= 0; sv_memwb <= 0;
      sv_last_ret <= 0; sv_exc_cycles <= 0;
      sv_exc_pending <= 1'b0; sv_frozen <= 1'b0;
    end else begin
      if (pipe_advance) begin
        if (!redirect_ex && !stall_id) begin sv_ifid <= sv_seq; sv_seq <= sv_seq + 1; end
        sv_idex  <= sv_ifid;
        sv_exmem <= sv_idex;
        sv_memwb <= sv_exmem;
      end

      // 1. No double retirement: retired instructions are strictly in fetch order
      if (memwb_valid_q && pipe_advance) begin
        a_retire_once: assert (sv_memwb > sv_last_ret)
          else $error("instruction %0d retired after %0d", sv_memwb, sv_last_ret);
        sv_last_ret <= sv_memwb;
      end

      // 2. No forwarding from squashed/bubble slots or from x0
      if (idex_valid_q) begin
        a_fwd_a_exmem: assert (fwd_a_sel != 2'b01 || (exmem_valid_q && exmem_ctrl_q.reg_write &&
                               exmem_rd_addr_q != 0 && exmem_rd_addr_q == idex_rs1_addr_q))
          else $error("bad EX/MEM forward on operand A");
        a_fwd_b_exmem: assert (fwd_b_sel != 2'b01 || (exmem_valid_q && exmem_ctrl_q.reg_write &&
                               exmem_rd_addr_q != 0 && exmem_rd_addr_q == idex_rs2_addr_q))
          else $error("bad EX/MEM forward on operand B");
        a_fwd_a_memwb: assert (fwd_a_sel != 2'b10 || (memwb_valid_q && memwb_ctrl_q.reg_write &&
                               memwb_rd_addr_q != 0 && memwb_rd_addr_q == idex_rs1_addr_q))
          else $error("bad MEM/WB forward on operand A");
        a_fwd_b_memwb: assert (fwd_b_sel != 2'b10 || (memwb_valid_q && memwb_ctrl_q.reg_write &&
                               memwb_rd_addr_q != 0 && memwb_rd_addr_q == idex_rs2_addr_q))
          else $error("bad MEM/WB forward on operand B");

        // 3. Load data is never forwarded from EX/MEM (load-use stall worked)
        a_load_use: assert (!(exmem_ctrl_q.mem_read && (fwd_a_sel == 2'b01 || fwd_b_sel == 2'b01)))
          else $error("load result used without a stall");
      end

      // 4. Precise exception: faulting instruction is squashed, fetch redirects,
      //    and the handler is the next instruction to reach EX, within a bound
      if (sv_exc_pending && idex_valid_q) begin
        a_handler_next: assert (idex_pc_q == TRAP_VECTOR)
          else $error("wrong-path PC %08h reached EX after a trap", idex_pc_q);
        sv_exc_pending <= 1'b0;
      end
      if (exception_ex && pipe_advance) sv_exc_pending <= 1'b1;

      if (exception_ex || (sv_exc_pending && !idex_valid_q)) begin
        sv_exc_cycles <= sv_exc_cycles + 1;
        a_redirect_bound: assert (sv_exc_cycles < REDIRECT_BOUND)
          else $error("trap handler did not reach EX in %0d cycles", REDIRECT_BOUND);
      end else sv_exc_cycles <= 0;

      // 5. A memory stall freezes the whole pipeline
      sv_frozen <= !pipe_advance;
      sv_snap_q <= sv_snap;
      if (sv_frozen) begin
        a_stall_freeze: assert (sv_snap == sv_snap_q)
          else $error("pipeline state changed during a memory stall");
      end
    end
  end

  // Effects of the previous cycle's squash
  a_trap_squash: assert property (@(posedge clk) disable iff (!rst_n)
      (exception_ex && pipe_advance) |=>
      (!exmem_valid_q && !idex_valid_q && !ifid_valid_q && if_pc == TRAP_VECTOR))
    else $error("trap did not flush and redirect");

  // ============================================================
  // BONUS: functional coverage (make cov)
  // ============================================================
  `define COV(name, cond) name: cover property (@(posedge clk) disable iff (!rst_n) (cond));

  logic ex_go, br_go;
  assign ex_go = idex_valid_q && pipe_advance;
  assign br_go = ex_go && idex_ctrl_q.is_branch;

  // Hazards
  `COV(c_haz_fwd_a_exmem,  ex_go && fwd_a_sel == 2'b01)
  `COV(c_haz_fwd_b_exmem,  ex_go && fwd_b_sel == 2'b01)
  `COV(c_haz_fwd_a_memwb,  ex_go && fwd_a_sel == 2'b10)
  `COV(c_haz_fwd_b_memwb,  ex_go && fwd_b_sel == 2'b10)
  `COV(c_haz_priority,     ex_go && fwd_a_sel == 2'b01 && memwb_valid_q &&
                           memwb_ctrl_q.reg_write && memwb_rd_addr_q == idex_rs1_addr_q)
  `COV(c_haz_x0_blocked,   ex_go && exmem_valid_q && exmem_ctrl_q.reg_write &&
                           exmem_rd_addr_q == 0 && idex_rs1_addr_q == 0)
  `COV(c_haz_loaduse_rs1,  pipe_advance && bubble_ex && idex_rd_addr_q == id_rs1_addr)
  `COV(c_haz_loaduse_rs2,  pipe_advance && bubble_ex && idex_rd_addr_q == id_rs2_addr)
  `COV(c_haz_store_fwd,    ex_go && idex_ctrl_q.mem_write && fwd_b_sel != 2'b00)
  `COV(c_haz_wb_id_bypass, pipe_advance && ifid_valid_q && wb_rd_we && wb_rd_addr != 0 &&
                           (wb_rd_addr == id_rs1_addr || wb_rd_addr == id_rs2_addr))

  // Branches and prediction
  `COV(c_br_beq_t,   br_go && idex_ctrl_q.branch_funct3 == 3'b000 &&  jump_taken_ex)
  `COV(c_br_beq_nt,  br_go && idex_ctrl_q.branch_funct3 == 3'b000 && !jump_taken_ex)
  `COV(c_br_bne_t,   br_go && idex_ctrl_q.branch_funct3 == 3'b001 &&  jump_taken_ex)
  `COV(c_br_bne_nt,  br_go && idex_ctrl_q.branch_funct3 == 3'b001 && !jump_taken_ex)
  `COV(c_br_blt_t,   br_go && idex_ctrl_q.branch_funct3 == 3'b100 &&  jump_taken_ex)
  `COV(c_br_blt_nt,  br_go && idex_ctrl_q.branch_funct3 == 3'b100 && !jump_taken_ex)
  `COV(c_br_bge_t,   br_go && idex_ctrl_q.branch_funct3 == 3'b101 &&  jump_taken_ex)
  `COV(c_br_bge_nt,  br_go && idex_ctrl_q.branch_funct3 == 3'b101 && !jump_taken_ex)
  `COV(c_br_bltu_t,  br_go && idex_ctrl_q.branch_funct3 == 3'b110 &&  jump_taken_ex)
  `COV(c_br_bltu_nt, br_go && idex_ctrl_q.branch_funct3 == 3'b110 && !jump_taken_ex)
  `COV(c_br_bgeu_t,  br_go && idex_ctrl_q.branch_funct3 == 3'b111 &&  jump_taken_ex)
  `COV(c_br_bgeu_nt, br_go && idex_ctrl_q.branch_funct3 == 3'b111 && !jump_taken_ex)
  `COV(c_br_jump,            ex_go && idex_ctrl_q.is_jump)
  `COV(c_br_pred_correct,    br_go && idex_pred_taken_q && !mispredict_ex)
  `COV(c_br_mispred_taken,   ex_go && mispredict_ex &&  jump_taken_ex && !idex_pred_taken_q)
  `COV(c_br_mispred_nottaken,ex_go && mispredict_ex && !jump_taken_ex &&  idex_pred_taken_q)
  `COV(c_br_mispred_target,  ex_go && mispredict_ex &&  jump_taken_ex &&  idex_pred_taken_q)

  // Exceptions
  `COV(c_exc_illegal,    exception_ex && pipe_advance && idex_ctrl_q.illegal)
  `COV(c_exc_ecall,      exception_ex && pipe_advance && idex_ctrl_q.is_ecall)
  `COV(c_exc_load_mis,   exception_ex && pipe_advance && misaligned && idex_ctrl_q.mem_read)
  `COV(c_exc_store_mis,  exception_ex && pipe_advance && misaligned && idex_ctrl_q.mem_write)
  `COV(c_exc_older_mem,  exception_ex && pipe_advance && exmem_valid_q &&
                         (exmem_ctrl_q.mem_read || exmem_ctrl_q.mem_write))

  // Caches and TLBs
  `COV(c_mem_ic_hit,      pipe_advance && if_stage_inst.tlb_hit && if_stage_inst.icache_inst.hit)
  `COV(c_mem_ic_miss,     if_stage_inst.tlb_hit && !if_stage_inst.icache_inst.hit &&
                          !if_stage_inst.icache_inst.busy_q)
  `COV(c_mem_dc_load_hit, pipe_advance && mem_stage_inst.tlb_hit && !mem_stage_inst.ctrl.mem_write &&
                          mem_stage_inst.dcache_inst.hit && !mem_stage_inst.dcache_inst.missed_q)
  `COV(c_mem_dc_load_miss,mem_stage_inst.tlb_hit && !mem_stage_inst.ctrl.mem_write &&
                          !mem_stage_inst.dcache_inst.hit && !mem_stage_inst.dcache_inst.busy_q)
  `COV(c_mem_dc_store_hit,  pipe_advance && mem_stage_inst.tlb_hit && mem_stage_inst.ctrl.mem_write &&
                            mem_stage_inst.dcache_inst.hit)
  `COV(c_mem_dc_store_miss, pipe_advance && mem_stage_inst.tlb_hit && mem_stage_inst.ctrl.mem_write &&
                            !mem_stage_inst.dcache_inst.hit)
  `COV(c_mem_dc_evict,    mem_stage_inst.tlb_hit && !mem_stage_inst.ctrl.mem_write &&
                          !mem_stage_inst.dcache_inst.hit && !mem_stage_inst.dcache_inst.busy_q &&
                          mem_stage_inst.dcache_inst.valid_q[mem_stage_inst.dcache_inst.set]
                                                            [mem_stage_inst.dcache_inst.victim])
  `COV(c_mem_itlb_miss,   if_stage_inst.itlb_inst.lookup_valid && !if_stage_inst.itlb_inst.match &&
                          !if_stage_inst.itlb_inst.walking_q)
  `COV(c_mem_dtlb_hit,    pipe_advance && mem_stage_inst.dtlb_inst.tlb_hit)
  `COV(c_mem_dtlb_miss,   mem_stage_inst.dtlb_inst.lookup_valid && !mem_stage_inst.dtlb_inst.match &&
                          !mem_stage_inst.dtlb_inst.walking_q)
  `COV(c_mem_dtlb_replace,mem_stage_inst.dtlb_inst.walking_q && mem_stage_inst.dtlb_inst.wait_q <= 1 &&
                          (&mem_stage_inst.dtlb_inst.valid_q))
  `COV(c_mem_both_stall,  !if_ready && !mem_ready)
  `undef COV
  /* verilator lint_on SYNCASYNCNET */
`endif

endmodule : core_top
