# Poor page locality: touch 6 different 4 KB pages, 3 times.
# 8 entries hold them all; TLB_ENTRIES=4 thrashes. Then a one-page loop.
    lui  x7, 1              # 4096 = page stride
    addi x6, x0, 3
    addi x3, x0, 0
pass:
    addi x1, x0, 0
    addi x5, x0, 6
page:
    sw   x5, 0(x1)
    lw   x2, 0(x1)
    add  x3, x3, x2
    add  x1, x1, x7
    addi x5, x5, -1
    bne  x5, x0, page
    addi x6, x6, -1
    bne  x6, x0, pass
    addi x5, x0, 40         # same page: all TLB hits
hot:
    lw   x2, 0(x0)
    add  x3, x3, x2
    addi x5, x5, -1
    bne  x5, x0, hot
    sw   x3, 4(x0)
    ebreak
