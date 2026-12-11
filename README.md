# 5-Stage Pipelined RV32I Processor

A 5-stage pipelined **RV32I** processor written in SystemVerilog, verified with **Verilator 5** against a Python golden reference model. The design is built up in phases: a baseline datapath, then hazard handling, branch prediction and precise exceptions, and finally a cache and TLB memory hierarchy.

**Team:** <Name 1 (ID)>, <Name 2 (ID)>, <Name 3 (ID)>, <Name 4 (ID)>
**ISA:** RV32I (32-bit base integer) · **Toolchain:** SystemVerilog, Verilator 5.0+, Python 3, GTKWave
**Demo video:** <link>

---

## 1. What We Are Building

A classic in-order pipeline with five stages:

```text
 IF ──► ID ──► EX ──► MEM ──► WB
 fetch  decode  ALU /   data    register
        + imm   branch  access  write-back
        gen     + fwd
```

| Stage | Responsibilities |
| :--- | :--- |
| **IF** | PC register, instruction fetch, next-PC selection (sequential, predicted, or redirected) |
| **ID** | Instruction decode, control signal generation (`ctrl_t`), immediate generation, register file read |
| **EX** | ALU operations, forwarding muxes, branch condition evaluation and target calculation |
| **MEM** | Load/store access, alignment checks |
| **WB** | Result selection and register file write (with WB-to-ID bypass) |

Pipeline registers sit between each pair of stages. The top level (`core_top.sv`) wires the stages together with the hazard unit, branch predictor, and memory hierarchy.

---

## 2. Features by Phase

### Phase 0 — Baseline Datapath
- Unmodified 5-stage datapath running hazard-free programs (dependencies spaced by 3+ instructions).
- Covers ALU ops, `lui`, `sw`, `lw`, and `ebreak`.
- Own smoke test in `tb/programs/phase0_basic.s`, checked against the golden model.

### Phase 1 — Pipeline Hazards
- **Full forwarding** from `EX/MEM` and `MEM/WB` into `EX`, with `EX/MEM` taking priority.
- **`x0` protection:** `x0` is never forwarded from.
- **Load-use stall:** one-cycle bubble when an instruction needs a value from a load immediately before it.
- At least 5 directed hazard tests (RAW chains, priority conflicts, load-use, `x0` writes, etc.).

### Phase 2 — Branches and Exceptions
- All RV32I branches: `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`.
- **Precise exceptions** with pipeline flush and handler redirect for:
  - `ECALL`
  - illegal instruction
  - misaligned load/store
- **Branch prediction:** static not-taken baseline, upgraded to a **2-bit saturating-counter BHT + BTB**.
- CPI and misprediction rate comparison, static vs. dynamic.

### Phase 3 — Memory Hierarchy
- **Cache** (direct-mapped or 2-way set-associative) in front of memory.
- **TLB** (4–8 entries) with a single-level page table walk.
- Hit-rate and CPI measurements on locality traces.

### Bonus (Optional) — Assertions and Coverage
- Assertions for at least 4 pipeline invariants (no double retirement, no forwarding from squashed slots, bounded exception redirect, ...).
- Functional coverage over hazards, branches, exceptions, and cache/TLB events.

---

## 3. Status

Update this table as the project progresses.

| Phase | Status | Notes |
| :--- | :--- | :--- |
| 0 — Baseline | ☐ | |
| 1 — Hazards | ☐ | |
| 2 — Branches and exceptions | ☐ | |
| 3 — Cache and TLB | ☐ | |
| Bonus — Assertions and coverage | ☐ | |

---

## 4. Repository Layout

```text
rv32i-core/
├── rtl/
│   ├── rv32i_pkg.sv          # Shared enums and ctrl_t struct
│   ├── regfile.sv            # 32x32 register file with WB-to-ID bypass
│   ├── alu.sv                # 32-bit ALU
│   ├── imem.sv, dmem.sv      # Ideal instruction / data memories
│   ├── if_stage.sv           # Fetch
│   ├── id_stage.sv           # Decode + immediate generation
│   ├── ex_stage.sv           # Execute + forwarding muxes
│   ├── mem_stage.sv          # Memory access
│   ├── wb_stage.sv           # Write-back
│   ├── hazard_unit.sv        # Forwarding and stall logic (Phase 1)
│   ├── branch_predictor.sv   # BHT + BTB (Phase 2)
│   ├── cache.sv              # Cache (Phase 3)
│   ├── tlb.sv                # TLB + page table walk (Phase 3)
│   └── core_top.sv           # Top-level pipeline
├── tb/
│   ├── tb_core.sv            # Verilator testbench (writes dump.vcd, retire_log.txt)
│   └── programs/             # Assembly test programs (.s / .hex)
├── sw/
│   ├── asm.py                # RV32I assembler (.s -> .hex)
│   ├── golden_model.py       # Reference simulator
│   └── run_test.py           # Assemble + simulate + diff runner
├── docs/
│   └── report_template.md    # Final report template
└── Makefile                  # Verilator build and test targets
```

---

## 5. Setup

**Ubuntu / WSL:**
```bash
sudo apt update
sudo apt install -y verilator build-essential make git python3 gtkwave
```

**macOS:**
```bash
brew install verilator make git python
```

**Windows (MSYS2 UCRT64):**
```bash
pacman -S --needed --noconfirm mingw-w64-ucrt-x86_64-verilator mingw-w64-ucrt-x86_64-gcc make git mingw-w64-ucrt-x86_64-python
```

Verilator 5.0 or newer is required.

---

## 6. Build and Test

```bash
# Phase 0 smoke test
make test PROGRAM=tb/programs/phase0_basic.s

# Default test (Phase 1 hazard program)
make test

# Any custom program (must end with ebreak)
make test PROGRAM=tb/programs/my_test.s

# Clean build artifacts (required before zipping for submission)
make clean
```

Each `make test` run:

1. Assembles the `.s` file to `.hex` with `sw/asm.py`.
2. Simulates the RTL in Verilator, producing `retire_log.txt` and `dump.vcd`.
3. Runs `sw/golden_model.py` to produce `golden_log.txt`.
4. Diffs the two logs and prints **PASS** or **FAIL**.

**Waveforms:**
```bash
gtkwave dump.vcd
```

---

## 7. Verification Strategy

- **Golden-model comparison:** every program's retirement trace from the RTL must match the reference simulator exactly.
- **Directed tests:** hand-written assembly per feature (forwarding paths, load-use, each branch type, each exception type, cache and TLB hit/miss/eviction cases).
- **Performance measurement:** CPI for static vs. dynamic prediction; cache and TLB hit rates on locality traces.
- **Waveform inspection:** key scenarios are checked in `dump.vcd` and screenshotted in the report.

| Test | Phase | What it covers |
| :--- | :--- | :--- |
| `phase0_basic.s` | 0 | Hazard-free ALU, `lui`, `lw`/`sw`, `ebreak` |
| `sample_hazards.s` | 1 | RAW and load-use hazards |
| `sample_branch.s` | 2 | Loop / branch behavior |
| <add your own> | | |

---

## 8. Results

*(Fill in as measurements are collected.)*

| Metric | Value |
| :--- | :--- |
| CPI, static not-taken | |
| CPI, 2-bit BHT + BTB | |
| Branch misprediction rate | |
| Cache hit rate | |
| TLB hit rate | |

---

## 9. Team Contributions

| Member | Student ID | Contribution |
| :--- | :--- | :--- |
|zyad yasser |91240334 | phase 0 & 1 |
| | | |
| | | |
| | | |

---

## 10. AI Usage

Each phase's section of the final report documents which AI tools and prompts were used, what they produced, and how the output was verified, corrected, or rejected against Verilator waveforms and the RV32I specification.

---

## 11. Submission

- **Deadline:** Tuesday, December 22, 2026 (no late submissions).
- **Platform:** Google Classroom, one submission per group.
- **Deliverables:** `Group<N>_rv32i.zip` (run `make clean` first), the final PDF report, and the ~15-minute demo video link with all members participating.
