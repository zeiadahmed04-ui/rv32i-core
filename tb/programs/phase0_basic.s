# ============================================================
# phase0_basic.s — PHASE 0 SMOKE TEST
# Hazard-free RV32I program. Each producer/consumer pair is
# separated by at least 3 independent instructions / nops.
# Exercises: addi, add, sub, xor, lui, sw, lw, ebreak
# Run with:  make test PROGRAM=tb/programs/phase0_basic.s
# ============================================================

_start:
    # ---- Part 1: Basic ALU ops with 3+ instruction spacing ----

    addi x1, x0, 10          # x1 = 10
    addi x2, x0, 3           # x2 = 3   (independent)
    addi x3, x0, 0           # x3 = 0   (independent)
    addi x4, x0, 0           # x4 = 0   (independent)

    add  x5, x1, x2          # x5 = 13  (reads x1,x2 -> spaced 3 instrs back)
    nop
    nop
    nop

    sub  x6, x1, x2          # x6 = 7   (reads x1,x2 -> spaced)
    nop
    nop
    nop

    xor  x7, x1, x2          # x7 = 10 ^ 3 = 9
    nop
    nop
    nop

    add  x8, x5, x6          # x8 = 13 + 7 = 20 (x5,x6 spaced 3 back)
    nop
    nop
    nop

    # ---- Part 2: lui ----

    lui  x9, 0x12345         # x9 = 0x12345000
    nop
    nop
    nop

    add  x10, x9, x2         # x10 = 0x12345003 (x9 spaced 3 back)
    nop
    nop
    nop

    # ---- Part 3: Memory access (sw then lw with 3+ spacing) ----

    # store x8 (20) to address 0x100 (x11 = base)
    addi x11, x0, 0x100      # x11 = 0x100
    nop
    nop
    nop

    sw   x8, 0(x11)          # mem[0x100] = 20
    nop
    nop
    nop

    # load back into x12; x12 is not read for 3+ instrs
    lw   x12, 0(x11)         # x12 = mem[0x100] = 20
    nop
    nop
    nop

    add  x13, x12, x2        # x13 = 20 + 3 = 23 (x12 spaced 3 back)
    nop
    nop
    nop

    # store x13 to a second location to prove store works again
    addi x14, x0, 0x104      # x14 = 0x104
    nop
    nop
    nop

    sw   x13, 0(x14)         # mem[0x104] = 23
    nop
    nop
    nop

    lw   x15, 0(x14)         # x15 = 23
    nop
    nop
    nop

    add  x16, x15, x1        # x16 = 23 + 10 = 33

    # ---- Part 4: Halt ----
    ebreak