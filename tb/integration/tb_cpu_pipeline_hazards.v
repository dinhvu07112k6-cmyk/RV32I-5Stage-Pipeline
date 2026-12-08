`timescale 1ns/1ps

// Mục tiêu: chứng minh forwarding, stall và flush hoạt động đúng trong cpu_pipeline thật.
// Đầu vào: programs/pipeline/hazard.hex (10 lệnh), cố ý KHÔNG chèn NOP; mỗi loại hazard một trường hợp tiêu biểu.
// Ý tưởng: mỗi trường hợp ghi vào một thanh ghi riêng. Thiếu cơ chế xử lý thì thanh ghi đó ra
//   giá trị ở cột "Nếu thiếu", nên nhìn thanh ghi sai là biết cơ chế nào hỏng.
//   Trường hợp                  Thanh ghi    Mong đợi  Nếu thiếu  Xử lý bởi
//   ghi x1 = 5                  x1           5
//   đọc x1 ngay sau (cách 1)    x2           6         1          forwarding MEM -> EX (forward_a_E = 10)
//   đọc x1 cách 2 lệnh          x3           7         2          forwarding WB -> EX (forward_a_E = 01)
//   LW rồi dùng ngay (load-use) x5           6         0          stall 1 chu kỳ (stall_F = 1)
//   2 lệnh ngay sau BEQ rẽ      x6, x7       0         1          flush (redirect_E = 1)
// Bộ đếm: đúng 1 lần stall và 1 lần nhảy (BEQ; không tính halt).
// Sóng: simulation/vcd/tb_cpu_pipeline_hazards.vcd: xem forward_a_E, stall_F, redirect_E, flush_D, flush_E.
// PERF: lenh=8 chu_ky=15 stall=1 nhay=1 CPI=1.88 IPC=0.53
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_hazards;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    `PERF_MONITOR(perf, "hazard", 0, dut);      // dừng đếm khi halt tới WB

    integer errors = 0, i;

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
        $dumpfile("simulation/vcd/tb_cpu_pipeline_hazards.vcd");
        $dumpvars(0, tb_cpu_pipeline_hazards);
        for (i = 0; i < 8; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        $dumpvars(0, dut.u_dmem.memory[0]);

        #1 $readmemh("programs/pipeline/hazard.hex", dut.u_imem.memory);
        #19 rst = 0;

        // Chờ halt tới WB; quá 2000 chu kỳ là treo.
        fork : wait_done
            wait (perf.done);
            #20000 begin $display("FAIL: hết giờ, chương trình chưa tới halt"); errors = errors + 1; end
        join_any
        disable wait_done;
        #1;

        $display("Forwarding:");
        check(dut.u_rf.registers[1], 5, "x1 (ghi x1 = 5)");
        check(dut.u_rf.registers[2], 6, "x2 (MEM -> EX)");
        check(dut.u_rf.registers[3], 7, "x3 (WB -> EX)");
        $display("Stall (load-use):");
        check(dut.u_rf.registers[4], 5, "x4 (lw)");
        check(dut.u_rf.registers[5], 6, "x5 (load-use, stall)");
        check(perf.stall, 1, "so chu ky stall");
        $display("Flush:");
        check(dut.u_rf.registers[6], 0, "x6 (khe 1 sau BEQ)");
        check(dut.u_rf.registers[7], 0, "x7 (khe 2 sau BEQ)");
        check(perf.nhay, 1, "so lan nhay");

        if (errors == 0) $display("RESULT: PASS tb_cpu_pipeline_hazards forwarding, 1 stall, 1 flush đúng");
        else             $display("RESULT: FAIL tb_cpu_pipeline_hazards %0d lỗi", errors);
        $finish;
    end
endmodule
