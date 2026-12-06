`timescale 1ns/1ps

// Hệ thống: chạy programs/pipeline/sum_1_to_n.hex (1 + 2 + ... + 10) trên cpu_pipeline.
// Xem: simulation/vcd/tb_cpu_pipeline_sum.vcd (dut.u_rf.registers[...], dut.u_dmem.memory[...]).
// pc_F dừng ở halt 0x24 sau 64 chu kỳ (không NOP: dùng forwarding và flush). Mong đợi: x1 = x2 = 11, x3 = x4 = 55, memory[0] = 55.
// Dòng PERF mong đợi: lenh=45 nop=0 chu_ky=69 stall=0 nhay=10 CPI=1.53
//   (45 + 4 + 2 x 10; chu_ky đếm tới khi halt tới WB nên lớn hơn số chu kỳ tới lúc pc_F = halt).
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_sum;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    // Đo hiệu năng: in dòng PERF khi halt tới WB (xem tb/system/perf_monitor.vh).
    `PERF_MONITOR(perf, "sum_1_to_n", dut);

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_sum.vcd");
        $dumpvars(0, tb_cpu_pipeline_sum);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/sum_1_to_n.hex", dut.u_imem.memory);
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
