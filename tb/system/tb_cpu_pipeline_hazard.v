`timescale 1ns/1ps

// Chạy hazard.hex (không NOP). Sóng: simulation/vcd/tb_cpu_pipeline_hazard.vcd.
//   Trường hợp                  Thanh ghi    Mong đợi  Nếu thiếu  Xử lý bởi
//   ghi x1 = 5                  x1           5
//   đọc x1 cách 1 lệnh          x2           6         1          forwarding MEM -> EX (forward_a_E = 10)
//   đọc x1 cách 2 lệnh          x3           6         1          forwarding WB -> EX (forward_a_E = 01)
//   đọc x1 cách 3 lệnh          x4           6         1          forwarding WB -> ID
//   đọc x1 cách 4 lệnh          x5           6
//   2 lệnh ngay sau JAL         x6, x7       0         1          flush (redirect_E = 1)
//   lệnh thứ 3 sau JAL          x8           0
//   LW ngay sau SW (RAM[0] = 5) x10          5
//   load-use cách 1 lệnh        x11          5         0          stall 1 chu kỳ (stall_F = 1)
//   load-use cách 4 lệnh        x12          5
//   2 lệnh ngay sau BEQ rẽ      x13, x14     0         1          flush (redirect_E = 1)
//   lệnh thứ 3 sau BEQ          x15          0
// PERF: lenh=15 nop=3 chu_ky=24 stall=1 nhay=2 CPI=1.60 CPI_co_ich=2.00
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_hazard;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    `PERF_MONITOR(perf, "hazard", dut);

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_hazard.vcd");
        $dumpvars(0, tb_cpu_pipeline_hazard);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/hazard.hex", dut.u_imem.memory);
        #19 rst = 0;
        // Dừng khi halt tới WB (hoặc hết giờ).
        fork
            wait (perf.done);
            #20000 $display("PERF: chua toi halt sau 2000 chu ky");
        join_any
        repeat (3) @(posedge clk);
        $finish;
    end
endmodule
