# ============================================================
# predictor.s - Phase 2 step 3: 2-bit BHT + BTB.
# Nested loops, a branch that alternates, and one function
# returning to two places (same JALR, different targets).
# Expected: x10 = 100, x11 = 20, x12 = 2
# ============================================================
    addi x1, x0, 0            # outer counter
    addi x2, x0, 10
    addi x10, x0, 0
    addi x11, x0, 0
    addi x12, x0, 0
outer:
    addi x3, x0, 0            # inner counter
    addi x4, x0, 10
inner:
    addi x10, x10, 1
    addi x3, x3, 1
    bne  x3, x4, inner
    andi x5, x1, 1            # alternates 0,1,0,1
    beq  x5, x0, even
    addi x11, x11, 4
even:
    addi x1, x1, 1
    blt  x1, x2, outer

    jal  x6, func             # first call site
    jal  x6, func             # second call site
    sw   x10, 0(x0)
    sw   x11, 4(x0)
    sw   x12, 8(x0)
    ebreak

func:
    addi x12, x12, 1
    jalr x0, x6, 0
