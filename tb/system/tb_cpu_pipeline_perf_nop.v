`timescale 1ns/1ps

// Chạy 3 chương trình bản có NOP (programs/pipeline/nop/) trên 3 CPU để so với bản không NOP.
// So bằng CPI_co_ich (không tính NOP là lệnh). Sóng: simulation/vcd/tb_cpu_pipeline_perf_nop.vcd.
// PERF mong đợi (bản không NOP: chu_ky 69, 85, 64):
//   sum_1_to_n: chu_ky=122 nop=53 CPI_co_ich=2.71
//   fibonacci:  chu_ky=145 nop=60 CPI_co_ich=2.23
//   all_instr:  chu_ky=88  nop=24 CPI_co_ich=1.83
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
        // Dừng khi cả 3 tới halt (hoặc hết giờ).
        fork
            wait (perf_sum.done && perf_fib.done && perf_all.done);
            #20000 $display("PERF: chua toi halt sau 2000 chu ky");
        join_any
        repeat (3) @(posedge clk);
        $finish;
    end
endmodule
