`timescale 1ns/1ps

// HIỆU NĂNG: chạy 3 chương trình bản CŨ có chèn NOP (programs/pipeline/nop/*.hex) trên 3 CPU
// song song, để so với bản không NOP (tb_cpu_pipeline_sum, _fibonacci, _all_instr).
// Hai bản cho cùng kết quả; khác nhau ở số chu kỳ. So bằng CPI_co_ich (không tính NOP là lệnh):
// CPI thường của bản có NOP trông thấp vì NOP cũng được đếm là lệnh.
// Xem: simulation/vcd/tb_cpu_pipeline_perf_nop.vcd (perf_sum.*, perf_fib.*, perf_all.*).
// Dòng PERF mong đợi (bản không NOP để so: chu_ky 69, 85, 64):
//   sum_1_to_n (co NOP): lenh=98 nop=53 chu_ky=122 ... CPI_co_ich=2.71
//   fibonacci (co NOP):  lenh=125 nop=60 chu_ky=145 ... CPI_co_ich=2.23
//   all_instr (co NOP):  lenh=72 nop=24 chu_ky=88 ... CPI_co_ich=1.83
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_perf_nop;
    reg clk = 0, rst = 1;
    cpu_pipeline cpu_sum (.clk(clk), .rst(rst));
    cpu_pipeline cpu_fib (.clk(clk), .rst(rst));
    cpu_pipeline cpu_all (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    `PERF_MONITOR(perf_sum, "sum_1_to_n (co NOP)", cpu_sum);
    `PERF_MONITOR(perf_fib, "fibonacci (co NOP)", cpu_fib);
    `PERF_MONITOR(perf_all, "all_instr (co NOP)", cpu_all);

    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_perf_nop.vcd");
        $dumpvars(1, tb_cpu_pipeline_perf_nop);
        $dumpvars(1, perf_sum, perf_fib, perf_all);
        #1 $readmemh("programs/pipeline/nop/sum_1_to_n.hex", cpu_sum.u_imem.memory);
        $readmemh("programs/pipeline/nop/fibonacci.hex", cpu_fib.u_imem.memory);
        $readmemh("programs/pipeline/nop/all_instr.hex", cpu_all.u_imem.memory);
        #19 rst = 0;
        // Dừng khi cả 3 chương trình tới halt; dự phòng nếu có chương trình không tới được halt.
        fork
            wait (perf_sum.done && perf_fib.done && perf_all.done);
            #20000 $display("PERF: chua toi halt sau 2000 chu ky");
        join_any
        repeat (3) @(posedge clk);
        $finish;
    end
endmodule
