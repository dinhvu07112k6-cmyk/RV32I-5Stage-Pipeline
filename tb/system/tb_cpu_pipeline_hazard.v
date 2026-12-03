`timescale 1ns/1ps

// Hệ thống: HAZARD. Chạy programs/pipeline/hazard.hex (CỐ Ý không chèn NOP) trên cpu_pipeline.
// Xem: simulation/vcd/tb_cpu_pipeline_hazard.vcd (dut.u_rf.registers[...], dut.u_dmem.memory[...]).
// pc_F dừng ở halt 0x50. So sánh giá trị trên sóng với 2 cột:
//
//   Trường hợp                  Thanh ghi    Hiện tại  Đúng ISA  Cần thêm
//   ghi x1 = 5                  x1           5         5
//   đọc x1 cách 1-3 lệnh        x2, x3, x4   1         6         forwarding
//   đọc x1 cách 4 lệnh          x5           6         6
//   2 lệnh ngay sau JAL         x6, x7       1         0         flush
//   lệnh thứ 3 sau JAL          x8           0         0
//   LW ngay sau SW (RAM[0] = 5) x10          5         5
//   load-use cách 1 lệnh        x11          0         5         stall
//   load-use cách 4 lệnh        x12          5         5
//   2 lệnh ngay sau BEQ rẽ      x13, x14     1         0         flush
//   lệnh thứ 3 sau BEQ          x15          0         0
//
// CPU hiện chưa có forwarding/stall/flush nên khớp cột "Hiện tại".
// Khi nhóm làm xong phần xử lý hazard, mọi thanh ghi phải khớp cột "Đúng ISA".
module tb_cpu_pipeline_hazard;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_hazard.vcd");
        $dumpvars(0, tb_cpu_pipeline_hazard);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/hazard.hex", dut.u_imem.memory);
        #19 rst = 0;
        #350 $finish;
    end
endmodule
