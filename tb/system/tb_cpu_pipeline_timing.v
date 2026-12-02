`timescale 1ns/1ps

// Kiểm thử hệ thống: thời gian và reset của cpu_pipeline.
// Chương trình viết thẳng trong testbench:
//   0x00..0x24: addi x(k), x0, 3k   (k = 1..10, không phụ thuộc nhau)
//   0x28:       lui  x5, 0xFFFFF    (lệnh không hỗ trợ: không được ghi)
//   0x2C:       sw   x3, 64(x0)     (RAM[0x40] = 9)
//   còn lại:    NOP
// Kiểm tra:
// - Trong reset: pc_F = 0, valid_W = 0, wb_write_en = 0.
// - Độ trễ 5 tầng: lệnh đầu tiên tới WB sau đúng 4 cạnh lên kể từ khi nhả reset.
// - Thông lượng CPI = 1: 10 lệnh ghi về ở 10 chu kỳ liên tiếp, đúng thứ tự.
// - PC tăng 4 mỗi chu kỳ; lệnh không hỗ trợ và NOP không ghi Register File.
// - Reset giữa lúc chạy: PC về 0, các tầng rỗng, Register File bị xóa,
//   sau khi nhả reset CPU chạy lại y hệt lần đầu.
// - Reset đúng lúc SW đang ở tầng MEM: bộ nhớ không bị ghi.
module tb_cpu_pipeline_timing;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_timing.vcd");
        $dumpvars(0, tb_cpu_pipeline_timing);
    end
`endif

    reg clk, rst;
    wire [31:0] pc_F, instr_F, write_data_W;
    wire        valid_W, wb_write_en;
    wire [4:0]  rd_W;

    cpu_pipeline dut (
        .clk(clk), .rst(rst), .pc_F(pc_F), .instr_F(instr_F),
        .valid_W(valid_W), .rd_W(rd_W), .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer k, i, run;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 40)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h", $time, name, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_cpu_pipeline_timing (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_cpu_pipeline_timing (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // addi rd, x0, imm
    function [31:0] addi_x0(input [4:0] rd, input [11:0] imm);
        addi_x0 = {imm, 5'd0, 3'b000, rd, 7'b0010011};
    endfunction

    // Chạy 16 chu kỳ từ lúc nhả reset và kiểm tra từng chu kỳ.
    task run_and_check;
        begin
            @(negedge clk); rst = 0;
            for (k = 1; k <= 16; k = k + 1) begin
                @(posedge clk); #1;
                check("PC tang 4 moi chu ky", pc_F, 4 * k);
                if (k <= 3) begin
                    check("dang nap pipeline: WB rong", valid_W, 1'b0);
                    check("dang nap pipeline: khong ghi", wb_write_en, 1'b0);
                end else if (k <= 13) begin
                    // Sau cạnh lên thứ k, lệnh thứ (k - 4) đang ở WB.
                    check("WB hop le", valid_W, 1'b1);
                    check("WB ghi lien tiep (CPI = 1)", wb_write_en, 1'b1);
                    check("WB dung thu tu rd", rd_W, k - 3);
                    check("WB dung du lieu", write_data_W, 3 * (k - 3));
                end else if (k == 14) begin
                    check("LUI khong ho tro: van hop le o WB", valid_W, 1'b1);
                    check("LUI khong ho tro: khong ghi", wb_write_en, 1'b0);
                end else if (k == 15) begin
                    check("SW: hop le o WB", valid_W, 1'b1);
                    check("SW: khong ghi Register File", wb_write_en, 1'b0);
                    check("SW da ghi RAM[0x40] = 9", dut.u_dmem.memory[16], 32'd9);
                end else begin
                    check("NOP: hop le o WB", valid_W, 1'b1);
                    check("NOP: khong ghi", wb_write_en, 1'b0);
                end
            end
            for (i = 1; i <= 10; i = i + 1)
                check("Register File sau 10 lenh", dut.u_rf.registers[i], 3 * i);
            check("x5 khong bi LUI ghi de", dut.u_rf.registers[5], 32'd15);
        end
    endtask

    initial begin
        clk = 0; rst = 1;
        #1;
        for (i = 0; i < 10; i = i + 1)
            dut.u_imem.memory[i] = addi_x0(i + 1, 3 * (i + 1));
        dut.u_imem.memory[10] = 32'hfffff2b7;   // lui x5, 0xFFFFF (không hỗ trợ)
        dut.u_imem.memory[11] = 32'h04302023;   // sw x3, 64(x0)

        // 1. Trong reset.
        for (k = 0; k < 3; k = k + 1) begin
            @(posedge clk); #1;
            check("reset: pc_F = 0", pc_F, 32'd0);
            check("reset: valid_W = 0", valid_W, 1'b0);
            check("reset: wb_write_en = 0", wb_write_en, 1'b0);
        end

        // 2. Lần chạy đầu.
        run_and_check;

        // 3. Reset giữa lúc chạy (giữ 2 chu kỳ).
        @(negedge clk); rst = 1;
        @(posedge clk); #1;
        check("reset giua chung: pc_F = 0", pc_F, 32'd0);
        check("reset giua chung: valid_W = 0", valid_W, 1'b0);
        check("reset giua chung: khong ghi", wb_write_en, 1'b0);
        check("reset giua chung: tang EX rong", dut.valid_E, 1'b0);
        check("reset giua chung: tang MEM rong", dut.valid_M, 1'b0);
        @(posedge clk); #1;
        for (i = 0; i < 32; i = i + 1)
            check("reset xoa Register File", dut.u_rf.registers[i], 32'd0);

        // 4. Chạy lại: phải y hệt lần đầu.
        run_and_check;

        // 5. Reset đúng lúc SW ở tầng MEM: SW vào EX/MEM ở cạnh lên thứ 14,
        //    nên bật reset trước cạnh lên thứ 15 thì RAM không được ghi.
        @(negedge clk); rst = 1;
        @(posedge clk); @(posedge clk);
        dut.u_dmem.memory[16] = 32'd0;
        @(negedge clk); rst = 0;
        repeat (14) @(posedge clk);
        #1;
        check("SW dang o MEM", {dut.valid_M, dut.mem_write_M}, 2'b11);
        @(negedge clk); rst = 1;
        @(posedge clk); #1;
        check("reset chan SW o MEM", dut.u_dmem.memory[16], 32'd0);

        report;
    end

endmodule
