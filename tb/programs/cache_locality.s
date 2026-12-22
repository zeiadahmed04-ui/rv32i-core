# Good locality: write 64 words, then read them 4 times. Sum ends in x3.
    addi x5, x0, 256        # array size in bytes
    addi x1, x0, 0
init:
    sw   x1, 0(x1)
    addi x1, x1, 4
    bne  x1, x5, init
    addi x3, x0, 0
    addi x6, x0, 4          # passes
pass:
    addi x1, x0, 0
read:
    lw   x2, 0(x1)
    add  x3, x3, x2         # load-use
    addi x1, x1, 4
    bne  x1, x5, read
    addi x6, x6, -1
    bne  x6, x0, pass
    sw   x3, 512(x0)
    ebreak
