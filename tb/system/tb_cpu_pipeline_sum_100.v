`timescale 1ns/1ps

// Hệ thống + HIỆU NĂNG: chạy programs/pipeline/sum_1_to_100.hex (1 + 2 + ... + 100) trên cpu_pipeline.
// Chương trình đủ dài để thấy CPI ổn định: 4 chu kỳ lấp đầy pipeline không còn đáng kể,
// chi phí còn lại chủ yếu do flush 2 chu kỳ sau mỗi lần nhảy trong vòng lặp.
// Xem: simulation/vcd/tb_cpu_pipeline_sum_100.vcd (dut.u_rf.registers[...], dut.u_dmem.memory[0], perf.*).
// Mong đợi: x1 = x2 = 101, x3 = x4 = 5050 (0x13BA), memory[0] = 5050.
// Dòng PERF mong đợi: lenh=405 nop=0 chu_ky=609 stall=0 nhay=100 CPI=1.50
//   (405 + 4 + 2 x 100 = 609; mỗi vòng 4 lệnh mất 6 chu kỳ vì JAL quay lại bị flush 2 lệnh).
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_sum_100;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    // Đo hiệu năng: in dòng PERF khi halt tới WB (xem tb/system/perf_monitor.vh).
    `PERF_MONITOR(perf, "sum_1_to_100", dut);

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_sum_100.vcd");
        $dumpvars(0, tb_cpu_pipeline_sum_100);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        $dumpvars(0, dut.u_dmem.memory[0]);
        #1 $readmemh("programs/pipeline/sum_1_to_100.hex", dut.u_imem.memory);
        #19 rst = 0;
        // Dừng 3 chu kỳ sau khi halt tới WB; dự phòng nếu không tới được halt.
        fork
            wait (perf.done);
            #20000 $display("PERF: chua toi halt sau 2000 chu ky");
        join_any
        repeat (3) @(posedge clk);
        $finish;
    end
endmodule
