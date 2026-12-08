`timescale 1ns/1ps

// Mục tiêu: chạy đủ 16 loại lệnh trên CPU pipeline, tự so thanh ghi và RAM với kết quả đúng ISA.
// Đầu vào: programs/pipeline/all_instr.hex (20 lệnh, không chèn NOP), mỗi loại lệnh chạy ít nhất một lần
//   và ghi vào một thanh ghi riêng. Sóng: simulation/vcd/tb_cpu_pipeline_all_instr.vcd. Mong đợi:
//   x1 = 10, x2 = -3 (addi)       x3 = 7 (add)          x4 = 13 (sub)
//   x5 = 8 (and)                  x6 = -1 (or)          x7 = -9 (xor)
//   x8 = 1 (slt)                  x9 = 20 (sll)         x10 = 0x7FFFFFFE (srl)
//   x11 = 2 (andi)                x12 = 15 (ori)        x13 = 1 (slti)
//   memory[0] (địa chỉ 0) = 7 (sw)   x14 = 7 (lw)
//   x15 = 0 (bị flush sau beq rẽ) x16 = 0x48 (jal ghi PC + 4)   x17 = 0 (bị flush sau jal)
// PASS khi 17 thanh ghi và memory[0] đúng; FAIL nếu sai hoặc sau 2000 chu kỳ chưa tới halt.
// PERF: lenh=18 chu_ky=26 stall=0 nhay=2 CPI=1.44 IPC=0.69
`include "tb/system/perf_monitor.vh"

module tb_cpu_pipeline_all_instr;
    reg clk = 0, rst = 1;
    cpu_pipeline dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    `PERF_MONITOR(perf, "all_instr", 0, dut);   // dừng đếm khi halt tới WB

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
        $dumpfile("simulation/vcd/tb_cpu_pipeline_all_instr.vcd");
        $dumpvars(0, tb_cpu_pipeline_all_instr);
        for (i = 0; i < 18; i = i + 1) $dumpvars(0, dut.u_rf.registers[i]);
        $dumpvars(0, dut.u_dmem.memory[0]);
        #1 $readmemh("programs/pipeline/all_instr.hex", dut.u_imem.memory);
        #19 rst = 0;
        // Chờ halt tới WB; quá 2000 chu kỳ là treo.
        fork : wait_done
            wait (perf.done);
            #20000 begin $display("FAIL: hết giờ, chương trình chưa tới halt"); errors = errors + 1; end
        join_any
        disable wait_done;
        #1;

        $display("Kết quả:");
        check(dut.u_rf.registers[1],  10,           "x1 (addi)");
        check(dut.u_rf.registers[2],  -3,           "x2 (addi so am)");
        check(dut.u_rf.registers[3],  7,            "x3 (add)");
        check(dut.u_rf.registers[4],  13,           "x4 (sub)");
        check(dut.u_rf.registers[5],  8,            "x5 (and)");
        check(dut.u_rf.registers[6],  -1,           "x6 (or)");
        check(dut.u_rf.registers[7],  -9,           "x7 (xor)");
        check(dut.u_rf.registers[8],  1,            "x8 (slt co dau)");
        check(dut.u_rf.registers[9],  20,           "x9 (sll)");
        check(dut.u_rf.registers[10], 32'h7FFFFFFE, "x10 (srl logic)");
        check(dut.u_rf.registers[11], 2,            "x11 (andi)");
        check(dut.u_rf.registers[12], 15,           "x12 (ori)");
        check(dut.u_rf.registers[13], 1,            "x13 (slti)");
        check(dut.u_dmem.memory[0],   7,            "memory[0] (dia chi 0, sw)");
        check(dut.u_rf.registers[14], 7,            "x14 (lw)");
        check(dut.u_rf.registers[15], 0,            "x15 (flush sau beq)");
        check(dut.u_rf.registers[16], 32'h48,       "x16 (jal: PC + 4)");
        check(dut.u_rf.registers[17], 0,            "x17 (flush sau jal)");

        if (errors == 0) $display("RESULT: PASS tb_cpu_pipeline_all_instr 16 loại lệnh đúng");
        else             $display("RESULT: FAIL tb_cpu_pipeline_all_instr %0d lỗi", errors);
        $finish;
    end
endmodule
