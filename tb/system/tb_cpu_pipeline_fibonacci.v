`timescale 1ns/1ps

// Mục tiêu: chạy một bài toán hoàn chỉnh trên CPU pipeline, tự so 10 số Fibonacci trong RAM.
// Đầu vào: programs/pipeline/fibonacci.hex (12 lệnh, không chèn NOP): vòng lặp ghi a ra RAM rồi tính
//   (a, b) = (b, a + b), 10 vòng. Sóng: simulation/vcd/tb_cpu_pipeline_fibonacci.vcd. Mong đợi:
//   memory[0..9] (địa chỉ 0, 4, ..., 36) = 0, 1, 1, 2, 3, 5, 8, 13, 21, 34
//   memory[10] (địa chỉ 40) = 0 và x5 = 40: vòng lặp dừng đúng sau 10 số, không ghi thừa.
// PASS khi 10 ô RAM, memory[10] và x5 đúng; FAIL nếu sai hoặc sau 2000 chu kỳ chưa tới halt.
// PERF: lenh=74 chu_ky=98 stall=0 nhay=10 CPI=1.32 IPC=0.76
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_fibonacci;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    `PERF_MONITOR(perf, "fibonacci", 0, dut);   // dừng đếm khi halt tới WB

    reg [31:0] fib [0:9];       // 10 số Fibonacci đúng
    reg [8*40-1:0] name;
    integer errors = 0;
    // Tên phép kiểm tra viết không dấu: Icarus làm hỏng chữ có dấu khi truyền chuỗi qua task.
    task check(input [31:0] actual, input [31:0] expected, input [8*40-1:0] name);
        begin
            if (actual === expected)
                $display("  %0s = %0d (0x%h) OK", name, $signed(actual), actual);
            else begin
                $display("FAIL: %0s = %0d (0x%h), mong đợi %0d (0x%h)", name,
                         $signed(actual), actual, $signed(expected), expected);
                errors = errors + 1;
            end
        end
    endtask

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_fibonacci.vcd");
        $dumpvars(0, tb_cpu_pipeline_fibonacci);
        for (i = 0; i < 8; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        for (i = 0; i <= 10; i = i + 1) $dumpvars(0, dut.u_dmem.memory[i]);
        #1 $readmemh("programs/pipeline/fibonacci.hex", dut.u_imem.memory);
        #19 rst = 0;
        // Chờ halt tới WB; quá 2000 chu kỳ là treo.
        fork : wait_done
            wait (perf.done);
            #20000 begin $display("FAIL: hết giờ, chương trình chưa tới halt"); errors = errors + 1; end
        join_any
        disable wait_done;
        #1;

        // F(0) = 0, F(1) = 1, F(n) = F(n - 1) + F(n - 2).
        fib[0] = 0; fib[1] = 1;
        for (i = 2; i < 10; i = i + 1) fib[i] = fib[i - 1] + fib[i - 2];

        $display("RAM:");
        for (i = 0; i < 10; i = i + 1) begin
            $sformat(name, "memory[%0d] (dia chi %0d) = F(%0d)", i, 4 * i, i);
            check(dut.u_dmem.memory[i], fib[i], name);
        end
        // Vòng lặp phải dừng đúng sau 10 số: không ghi thừa ô thứ 11.
        check(dut.u_dmem.memory[10], 0, "memory[10] (dia chi 40, khong ghi thua)");
        check(dut.u_rf.registers[5], 40, "x5 (con tro cuoi = 40)");

        if (errors == 0) $display("RESULT: PASS tb_cpu_pipeline_fibonacci 10 số Fibonacci trong RAM đúng");
        else             $display("RESULT: FAIL tb_cpu_pipeline_fibonacci %0d lỗi", errors);
        $finish;
    end
endmodule
