`timescale 1ns/1ps

// Hệ thống: chạy programs/pipeline/fibonacci.hex trên cpu_pipeline.
// Xem: simulation/vcd/tb_cpu_pipeline_fibonacci.vcd (dut.u_rf.registers[...], dut.u_dmem.memory[...]).
// pc_F dừng ở halt 0x40 sau 80 chu kỳ (không NOP: dùng forwarding và flush). Mong đợi:
//   memory[0..9] = 0, 1, 1, 2, 3, 5, 8, 13, 21, 34
//   x8 = 34 (lw RAM[36]), x9 = 5 (lw RAM[20]), x5 = 40 (con trỏ)
// Dòng PERF mong đợi: lenh=65 nop=0 chu_ky=85 stall=0 nhay=8 CPI=1.31
//   (65 + 4 + 2 x 8; chu_ky đếm tới khi halt tới WB nên lớn hơn số chu kỳ tới lúc pc_F = halt).
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_fibonacci;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    // Đo hiệu năng: in dòng PERF khi halt tới WB (xem tb/system/perf_monitor.vh).
    `PERF_MONITOR(perf, "fibonacci", dut);

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_fibonacci.vcd");
        $dumpvars(0, tb_cpu_pipeline_fibonacci);
        for (i = 0; i < 32; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/fibonacci.hex", dut.u_imem.memory);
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
