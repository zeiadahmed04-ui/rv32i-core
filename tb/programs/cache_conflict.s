# Two addresses 256 B apart map to the same set.
# 2-way (16 sets): both stay cached. Direct-mapped (DC_WAYS=1): they thrash.
    addi x1, x0, 17
    sw   x1, 0(x0)
    addi x1, x0, 25
    sw   x1, 256(x0)
    addi x6, x0, 20
    addi x3, x0, 0
loop:
    lw   x2, 0(x0)
    add  x3, x3, x2
    lw   x4, 256(x0)
    add  x3, x3, x4
    addi x6, x6, -1
    bne  x6, x0, loop
    # byte/half stores into a cached line, then sign/zero-extended loads
    addi x7, x0, -2
    sb   x7, 1(x0)
    sh   x7, 258(x0)
    lb   x8, 1(x0)
    lbu  x9, 1(x0)
    lw   x10, 0(x0)
    lh   x11, 258(x0)
    lhu  x12, 258(x0)
    lw   x13, 256(x0)
    ebreak
