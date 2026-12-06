`timescale 1ns/1ps

// Hệ thống: chạy programs/pipeline/all_instr.hex (đủ 16 lệnh V1) trên cpu_pipeline.
// Xem: simulation/vcd/tb_cpu_pipeline_all_instr.vcd (dut.u_rf.registers[...], dut.u_dmem.memory[...]).
// pc_F dừng ở halt 0xA8 sau 59 chu kỳ (không NOP: dùng forwarding và flush). Mong đợi khi kết thúc (từ bộ mô phỏng tập lệnh):
//   x1 = 10          x2 = -3          x3 = 0xF0        x4 = 4
//   x5 = 7   (add)   x6 = 13  (sub)   x7 = 0   (and)   x8 = 0xFA (or)
//   x9 = 0xFFFFFF0D (xor)             x10 = 1  (slt)   x11 = 0  (slt)
//   x12 = 160 (sll)  x13 = 0x0FFFFFFF (srl)            x14 = 0x30 (andi)
//   x15 = 0xFFFFFFFA (ori)            x16 = 1  (slti)  x17 = 0  (slti)
//   x18 = 0xF0, x19 = -3, x20 = 13 (lw)                x21 = 1  (beq không rẽ)
//   x22 = x23 = 0 (bị flush sau beq rẽ) x24 = 0x78 (jal) x25 = 77, x29 = 99 (gọi/quay về)
//   x26 = 0xC5       x28 = 15 (vòng lặp 3 lần)          x0 = 0 (ghi x0 bị bỏ qua)
//   memory[0] = 13, [1] = 0xF0, [2] = -3, [4] = 15, [5] = 0xC5
module tb_cpu_pipeline_all_instr;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_all_instr.vcd");
        $dumpvars(0, tb_cpu_pipeline_all_instr);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/all_instr.hex", dut.u_imem.memory);
        #19 rst = 0;
        #900 $finish;
    end
endmodule
