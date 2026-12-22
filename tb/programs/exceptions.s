# ============================================================
# exceptions.s - Phase 2 step 2: precise exceptions.
# Before each fault, x30 holds the address to resume at.
# The handler at 0x100 counts the trap in x20 and jumps to x30.
# Expected at the end: x20 = 6 (traps), x31 = 0 (nothing younger
# than a fault executed), x5 = 55 (faulting loads wrote nothing).
# ============================================================
    addi x5, x0, 55
    addi x6, x0, 99
    sw   x6, 0(x0)

# ---- 1. ECALL (older instruction x7 must still complete) ----
    auipc x30, 0
    addi x30, x30, 24
    addi x7, x0, 1
    ecall
    addi x31, x31, 1          # must be squashed
    sw   x5, 0(x0)            # must be squashed

# ---- 2. illegal instruction ----
    auipc x30, 0
    addi x30, x30, 20
    .word 0xFFFFFFFF
    addi x31, x31, 1
    sw   x5, 0(x0)

# ---- 3. misaligned lw, followed by a dependent instruction ----
    auipc x30, 0
    addi x30, x30, 20
    lw   x5, 2(x0)
    addi x31, x5, 1
    sw   x5, 0(x0)

# ---- 4. misaligned lh ----
    auipc x30, 0
    addi x30, x30, 16
    lh   x5, 1(x0)
    addi x31, x31, 1

# ---- 5. misaligned sw (memory must not change) ----
    auipc x30, 0
    addi x30, x30, 16
    sw   x5, 2(x0)
    addi x31, x31, 1

# ---- 6. misaligned sh ----
    auipc x30, 0
    addi x30, x30, 16
    sh   x5, 3(x0)
    addi x31, x31, 1

# ---- a fault on the wrong path must NOT trap ----
    beq  x0, x0, check
    ecall
    .word 0xFFFFFFFF

check:
    lw   x8, 0(x0)            # still 99
    sw   x20, 4(x0)           # 6
    sw   x31, 8(x0)           # 0
    sw   x5, 12(x0)           # 55
    ebreak

# ---- trap handler ----
.org 0x100
    addi x20, x20, 1
    jalr x0, x30, 0
