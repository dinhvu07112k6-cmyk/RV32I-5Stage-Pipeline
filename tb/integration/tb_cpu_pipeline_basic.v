`timescale 1ns/1ps

// Mục tiêu: chứng minh 5 tầng của cpu_pipeline thật chạy chồng lên nhau: 6 lệnh độc lập xong trong 10 chu kỳ.
// Đầu vào: programs/pipeline/basic.hex = addi x1..x6, x0, 10/20/30/40/50/60 (lệnh k ghi xk = 10 * k).
// Sóng: simulation/vcd/tb_cpu_pipeline_basic.vcd. Log in rd của lệnh ở từng tầng (0 = ô trống hoặc NOP).
// Mong đợi (đọc ngay tại cạnh lên, tức trạng thái của chu kỳ vừa qua):
//   chu kỳ  cạnh     IF  ID  EX  MEM  WB   ghi về
//   C1      25 ns    1   0   0   0    0    -
//   C2      35 ns    2   1   0   0    0    -
//   C3      45 ns    3   2   1   0    0    -
//   C4      55 ns    4   3   2   1    0    -
//   C5      65 ns    5   4   3   2    1    x1 = 10      <- pipeline đầy: 5 lệnh ở 5 tầng
//   C6      75 ns    6   5   4   3    2    x2 = 20
//   C7      85 ns    0   6   5   4    3    x3 = 30
//   C8      95 ns    0   0   6   5    4    x4 = 40
//   C9      105 ns   0   0   0   6    5    x5 = 50
//   C10     115 ns   0   0   0   0    6    x6 = 60      <- 6 lệnh xong trong 10 chu kỳ (6 + 4 lấp đầy)
// PASS khi: C5 có đủ 5 lệnh 5/4/3/2/1 ở 5 tầng; x1..x6 = 10..60; đúng 10 chu kỳ, 0 stall, 0 nhảy.
// PERF: lenh=6 chu_ky=10 stall=0 nhay=0 CPI=1.67 IPC=0.60
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_basic;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;                       // chu kỳ 10 ns

    `PERF_MONITOR(perf, "basic", 6, dut);       // dừng đếm khi đủ 6 lệnh tới WB

    integer errors = 0, cycle, i;
    reg [4:0] s_IF, s_ID, s_EX, s_MEM, s_WB;    // rd của lệnh ở từng tầng
    reg [8*40-1:0] name;

    // Tên phép kiểm tra viết không dấu: Icarus làm hỏng chữ có dấu khi truyền chuỗi qua task.
    task check(input [31:0] actual, input [31:0] expected, input [8*40-1:0] name);
        begin
            if (actual === expected) $display("  %0s = %0d (mong đợi %0d) OK", name, actual, expected);
            else begin
                $display("FAIL: %0s = %0d, mong đợi %0d", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_basic.vcd");
        $dumpvars(0, tb_cpu_pipeline_basic);
        for (i = 1; i <= 6; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);

        #1 $readmemh("programs/pipeline/basic.hex", dut.u_imem.memory);
        repeat (2) @(posedge clk);
        @(negedge clk) rst = 0;                 // nhả reset ở 20 ns, C1 là cạnh 25 ns

        // In lệnh ở từng tầng trong 10 chu kỳ.
        for (cycle = 1; cycle <= 10; cycle = cycle + 1) begin
            @(posedge clk);
            s_IF  = dut.instr_F[11:7];
            s_ID  = dut.valid_D ? dut.rd_D : 5'd0;
            s_EX  = dut.valid_E ? dut.rd_E : 5'd0;
            s_MEM = dut.valid_M ? dut.rd_M : 5'd0;
            s_WB  = dut.valid_W ? dut.rd_W : 5'd0;
            $display("C%0d | IF=%0d ID=%0d EX=%0d MEM=%0d WB=%0d", cycle, s_IF, s_ID, s_EX, s_MEM, s_WB);
            if (cycle == 5) begin               // pipeline đầy: 5 lệnh khác nhau cùng lúc
                check(s_IF, 5, "C5 lenh o IF");  check(s_ID, 4, "C5 lenh o ID");
                check(s_EX, 3, "C5 lenh o EX");  check(s_MEM, 2, "C5 lenh o MEM");
                check(s_WB, 1, "C5 lenh o WB");
            end
        end

        // Chờ bộ đếm báo xong (hoặc hết giờ), #1 để x6 ghi xong ở cạnh C10.
        fork : wait_done
            wait (perf.done);
            #1000 begin $display("FAIL: hết giờ, chưa đủ 6 lệnh tới WB"); errors = errors + 1; end
        join_any
        disable wait_done;
        #1;

        $display("Kết quả:");
        for (i = 1; i <= 6; i = i + 1) begin
            $sformat(name, "x%0d", i);
            check(dut.u_rf.registers[i], 10 * i, name);
        end
        check(perf.lenh, 6, "so lenh");
        check(perf.chu_ky, 10, "so chu ky");
        check(perf.stall, 0, "so stall");
        check(perf.nhay, 0, "so lan nhay");

        if (errors == 0) $display("RESULT: PASS tb_cpu_pipeline_basic 6 lệnh / 10 chu kỳ, pipeline đầy ở C5");
        else             $display("RESULT: FAIL tb_cpu_pipeline_basic %0d lỗi", errors);
        $finish;
    end
endmodule
