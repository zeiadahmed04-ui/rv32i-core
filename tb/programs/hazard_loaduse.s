addi x1, x0, 42
sw x1, 0(x0)
addi x0, x0, 0
addi x0, x0, 0
addi x0, x0, 0
lw x2, 0(x0)
addi x3, x2, 1
lw x4, 0(x0)
add x5, x1, x4
ebreak
