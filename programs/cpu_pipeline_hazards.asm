# Chạy liên tiếp, không chèn NOP để tránh hazard.
# SW tại địa chỉ 252 ghi giá trị 16 để báo hoàn tất chương trình.
    addi x1, x0, 5
    addi x1, x1, 2
    add x2, x1, x1
    sub x3, x2, x1
    and x4, x2, x1
    or x5, x2, x1
    xor x6, x5, x1
    slt x7, x1, x2
    sll x8, x1, x7
    srl x9, x8, x7
    andi x10, x5, 3
    ori x11, x10, 8
    slti x12, x1, 8
    addi x13, x0, -1
    slt x14, x13, x0
    sw x11, 0(x0)
    lw x15, 0(x0)
    add x16, x15, x1
    sw x16, 4(x0)
    lw x17, 4(x0)
    sw x17, 8(x0)
    addi x18, x0, 12
    sw x1, 0(x18)
    lw x19, 12(x0)
    beq x19, x1, taken
    sw x13, 16(x0)
    addi x20, x0, 99
taken:
    beq x1, x2, bad
    addi x21, x0, 3
loop:
    addi x21, x21, -1
    beq x21, x0, exit
    jal x0, loop
    sw x13, 16(x0)
    addi x20, x0, 88
exit:
    jal x22, link
    addi x20, x0, 77
    sw x13, 16(x0)
link:
    addi x23, x22, 1
    addi x24, x0, 4
    addi x25, x0, 6
    addi x26, x0, 8
    add x27, x24, x25
    lw x5, 0(x0)
    addi x28, x0, 5
    lw x5, 0(x0)
    jal x29, after_jump
    sw x13, 16(x0)
    addi x20, x0, 66
after_jump:
    addi x0, x0, 123
    add x30, x0, x1
    lw x0, 0(x0)
    add x30, x30, x0
    lw x6, 0(x0)
    addi x6, x0, 9
    add x31, x6, x1
# Load-use qua các nguồn còn lại: rs2 của R-type, rs1 (địa chỉ) của SW, rs2 của BEQ.
    sw x24, 20(x0)          # RAM[5] = 4: địa chỉ cho SW bên dưới
    lw x5, 4(x0)            # x5 = RAM[1] = 18
    add x5, x1, x5          # stall qua rs2 R-type: x5 = 7 + 18 = 25
    lw x6, 20(x0)           # x6 = 4
    sw x5, 20(x6)           # stall qua rs1 SW: RAM[6] = 25 (thiếu stall: địa chỉ 29, bị bỏ qua)
    lw x6, 12(x0)           # x6 = RAM[3] = 7
    beq x1, x6, beq_rs2     # stall qua rs2 BEQ: 7 == 7 -> nhảy
    sw x13, 16(x0)
    addi x5, x0, 55
beq_rs2:
    sw x31, 252(x0)
