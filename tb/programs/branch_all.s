# ============================================================
# branch_all.s - Phase 2 step 1: all six branches.
# x10 counts correct outcomes (expected 12).
# x31 must stay 0: it only changes if a branch goes the wrong way
# or a wrong-path instruction is not flushed.
# ============================================================
    addi x1, x0, 5
    addi x2, x0, 5
    addi x3, x0, -1          # signed -1, unsigned 0xFFFFFFFF
    addi x4, x0, 1

# ---- taken branches (the addi x31 must be flushed) ----
    beq  x1, x2, t1
    addi x31, x31, 1
t1: addi x10, x10, 1
    bne  x1, x4, t2
    addi x31, x31, 1
t2: addi x10, x10, 1
    blt  x3, x4, t3          # -1 < 1 (signed)
    addi x31, x31, 1
t3: addi x10, x10, 1
    bge  x4, x3, t4          # 1 >= -1 (signed)
    addi x31, x31, 1
t4: addi x10, x10, 1
    bltu x4, x3, t5          # 1 < 0xFFFFFFFF (unsigned)
    addi x31, x31, 1
t5: addi x10, x10, 1
    bgeu x3, x4, t6          # 0xFFFFFFFF >= 1 (unsigned)
    addi x31, x31, 1
t6: addi x10, x10, 1

# ---- not-taken branches (must fall through) ----
    beq  x1, x4, bad
    addi x10, x10, 1
    bne  x1, x2, bad
    addi x10, x10, 1
    blt  x4, x3, bad
    addi x10, x10, 1
    bge  x3, x4, bad
    addi x10, x10, 1
    bltu x3, x4, bad
    addi x10, x10, 1
    bgeu x4, x3, bad
    addi x10, x10, 1

# ---- forwarding into a branch ----
    addi x5, x0, 7
    addi x6, x0, 7
    beq  x5, x6, fwd_ok      # x5 from MEM/WB, x6 from EX/MEM
    addi x31, x31, 1
fwd_ok:

# ---- load-use into a branch (1 stall) ----
    sw   x10, 0(x0)
    lw   x7, 0(x0)
    beq  x7, x10, lu_ok
    addi x31, x31, 1
lu_ok:

# ---- a wrong-path store must not reach memory ----
    beq  x0, x0, done
    sw   x1, 8(x0)
    sw   x1, 12(x0)
bad:
    addi x31, x31, 1
done:
    sw   x10, 4(x0)
    sw   x31, 8(x0)
    ebreak
