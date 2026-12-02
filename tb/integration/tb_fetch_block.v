`timescale 1ns/1ps

// Kiểm thử tích hợp khối IF: PC + Instruction Memory + MUX PC tiếp theo + IF/ID.
// Nối giống hệt cpu_pipeline.v; testbench đóng vai tầng EX (redirect_E, target_E).
// - Reset: PC = 0, IF/ID rỗng.
// - Lấy lệnh tuần tự: mỗi chu kỳ PC + 4, IF/ID nhận đúng cặp (PC, lệnh) của chu kỳ trước.
// - Rẽ nhánh tới/lùi: PC nhận target; lệnh đang lấy lúc rẽ vẫn vào IF/ID (chưa có flush).
// - Target lệch hàng hoặc ngoài bộ nhớ: IF lấy NOP.
// - Reset giữa lúc chạy.
module tb_fetch_block;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_fetch_block.vcd");
        $dumpvars(0, tb_fetch_block);
    end
`endif

    localparam [31:0] NOP = 32'h00000013;

    reg         clk, rst;
    reg         redirect_E;
    reg  [31:0] target_E;
    wire [31:0] pc_F, instr_F, pc_next;
    wire        valid_D;
    wire [31:0] pc_D, instr_D;

    // IF giống cpu_pipeline.v
    assign pc_next = redirect_E ? target_E : pc_F + 32'd4;
    pc u_pc (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem (.addr(pc_F), .instr(instr_F));
    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] prev_pc;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h", $time, name, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_fetch_block (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_fetch_block (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Mỗi ô nhớ chứa một giá trị riêng để biết lệnh lấy từ ô nào.
    function [31:0] word_at(input [31:0] a);
        word_at = 32'hC0DE0000 | a[31:2];
    endfunction

    // Một chu kỳ lấy lệnh: kiểm tra PC mới và cặp (PC, lệnh) vừa vào IF/ID.
    task step(input [8*48-1:0] name, input [31:0] exp_pc_F, input [31:0] exp_pc_D, input [31:0] exp_instr_D);
        begin
            @(posedge clk); #1;
            check({name, " pc_F"},    pc_F,    exp_pc_F);
            check({name, " valid_D"}, valid_D, 1'b1);
            check({name, " pc_D"},    pc_D,    exp_pc_D);
            check({name, " instr_D"}, instr_D, exp_instr_D);
        end
    endtask

    initial begin
        clk = 0; rst = 1; redirect_E = 0; target_E = 0;
        #1;
        for (i = 0; i < 256; i = i + 1) u_imem.memory[i] = word_at(i * 4);

        // 1. Reset.
        @(posedge clk); #1;
        check("reset pc_F", pc_F, 32'd0);
        check("reset IF/ID", {valid_D, pc_D, instr_D}, 65'd0);
        check("IF doc o 0", instr_F, word_at(0));

        // 2. Lấy lệnh tuần tự trong 12 chu kỳ.
        @(negedge clk); rst = 0;
        for (i = 1; i <= 12; i = i + 1) begin
            step("tuan tu", i * 4, (i - 1) * 4, word_at((i - 1) * 4));
            check("instr_F khop PC", instr_F, word_at(pc_F));
        end
        // Lúc này pc_F = 0x30.

        // 3. Rẽ tới 0x80 trong một chu kỳ.
        @(negedge clk); redirect_E = 1; target_E = 32'h80;
        prev_pc = pc_F;
        step("re toi: PC = target", 32'h80, prev_pc, word_at(prev_pc));  // lệnh sai đường vẫn vào IF/ID
        @(negedge clk); redirect_E = 0;
        step("sau re toi", 32'h84, 32'h80, word_at(32'h80));
        step("sau re toi +1", 32'h88, 32'h84, word_at(32'h84));

        // 4. Rẽ lùi về 0x08.
        @(negedge clk); redirect_E = 1; target_E = 32'h08;
        step("re lui", 32'h08, 32'h88, word_at(32'h88));
        @(negedge clk); redirect_E = 0;
        step("sau re lui", 32'h0C, 32'h08, word_at(32'h08));

        // 5. Hai lần rẽ liên tiếp (rẽ ngay chu kỳ kế tiếp).
        @(negedge clk); redirect_E = 1; target_E = 32'h40;
        step("re lien tiep 1", 32'h40, 32'h0C, word_at(32'h0C));
        @(negedge clk); target_E = 32'h100;
        step("re lien tiep 2", 32'h100, 32'h40, word_at(32'h40));
        @(negedge clk); redirect_E = 0;
        step("sau re lien tiep", 32'h104, 32'h100, word_at(32'h100));

        // 6. Target lệch hàng / ngoài bộ nhớ: IF lấy NOP.
        @(negedge clk); redirect_E = 1; target_E = 32'h82;
        @(posedge clk); #1;
        check("target lech hang: NOP", instr_F, NOP);
        @(negedge clk); target_E = 32'h400;
        @(posedge clk); #1;
        check("target ngoai bo nho: NOP", instr_F, NOP);
        @(negedge clk); redirect_E = 0;
        step("NOP vao IF/ID", 32'h404, 32'h400, NOP);

        // 7. Reset giữa lúc chạy, rồi chạy lại từ 0.
        @(negedge clk); rst = 1;
        @(posedge clk); #1;
        check("reset giua chung pc_F", pc_F, 32'd0);
        check("reset giua chung IF/ID", {valid_D, pc_D, instr_D}, 65'd0);
        @(negedge clk); rst = 0;
        step("chay lai 1", 32'h04, 32'h00, word_at(0));
        step("chay lai 2", 32'h08, 32'h04, word_at(4));

        report;
    end

endmodule
