`timescale 1ns/1ps

// Ép (force) lệnh ở EX của cpu_pipeline thật để kiểm logic chọn PC: reset > nhảy > stall > PC + 4.
// ĐÚNG: dòng cuối "PASS tb_pipeline_pc: 17 kiểm tra PC".
// SAI: dừng ở "FAIL <trường hợp>: mong đợi PC=..., thực tế ...".
module tb_pipeline_pc;
    reg clk = 0;
    reg rst = 1;
    always #5 clk = ~clk;

    //==================== Tín hiệu giả lập tầng EX ====================
    // ex_* được force vào lệnh ở EX; hold_pc vào stall_F.
    reg ex_valid = 0;
    reg ex_branch = 0;
    reg ex_jump = 0;
    reg hold_pc = 0;
    reg [31:0] ex_pc = 0;
    reg [31:0] ex_imm = 0;
    reg [31:0] ex_rs1 = 0;
    reg [31:0] ex_rs2 = 0;
    wire [31:0] pc_F;
    integer checks = 0;

    cpu_pipeline dut (.clk(clk), .rst(rst), .pc_F(pc_F));

    //==================== Task kiểm tra ====================
    // check_pc: so pc_F ngay lúc gọi.
    task check_pc;
        input [31:0] expected;
        input [8*64-1:0] description;
        begin
            if (pc_F !== expected)
                $fatal(1, "FAIL %0s: mong đợi PC=%h, thực tế %h", description, expected, pc_F);
            checks = checks + 1;
            $display("PASS %0s PC=%h", description, pc_F);
        end
    endtask

    // check_next: so pc_F sau cạnh lên kế tiếp.
    task check_next;
        input [31:0] expected;
        input [8*64-1:0] description;
        begin
            @(posedge clk);
            #1;
            check_pc(expected, description);
        end
    endtask

    //==================== Kịch bản ====================
    initial begin
        force dut.valid_E = ex_valid;
        force dut.branch_E = ex_branch;
        force dut.jump_E = ex_jump;
        force dut.pc_E = ex_pc;
        force dut.imm_E = ex_imm;
        force dut.rs1_value_E = ex_rs1;
        force dut.rs2_value_E = ex_rs2;
        force dut.rs1_E = 5'd0;         // x0: forwarding không can thiệp
        force dut.rs2_E = 5'd0;
        force dut.stall_F = hold_pc;
        if ($test$plusargs("vcd")) begin
            $dumpfile("simulation/pipeline_pc.vcd");
            $dumpvars(0, tb_pipeline_pc);
        end

        // 1. Reset rồi lấy lệnh tuần tự: PC + 4 mỗi chu kỳ.
        check_next(0, "reset ban dau");
        @(negedge clk); rst = 0;
        check_next(4, "lay lenh tuan tu");
        check_next(8, "lay lenh tuan tu lan 2");

        // 2. Stall: PC đứng yên.
        @(negedge clk); hold_pc = 1;
        check_next(8, "stall giu PC");
        check_next(8, "stall giu PC them 1 chu ky");

        // 3. BEQ ở EX (pc 100, imm 16, 7 == 7): pc_next = 116 ngay, PC đổi ở cạnh lên.
        @(negedge clk);
        hold_pc = 0; ex_valid = 1; ex_branch = 1;
        ex_pc = 32'd100; ex_imm = 32'd16;
        ex_rs1 = 32'd7; ex_rs2 = 32'd7;
        #1;
        check_pc(8, "PC giu nguyen truoc canh len");
        if (dut.pc_next !== 32'd116 || dut.redirect_E !== 1'b1)
            $fatal(1, "FAIL: BEQ phải dùng PC của lệnh ở EX cộng immediate");
        check_next(116, "BEQ re toi");

        // 4. BEQ không rẽ (7 != 8): PC + 4.
        @(negedge clk); ex_rs2 = 32'd8;
        check_next(120, "BEQ khong re");

        // 5. BEQ rẽ lùi với imm âm: 80 - 16 = 64.
        @(negedge clk);
        ex_rs2 = 32'd7; ex_pc = 32'd80; ex_imm = -32'd16;
        check_next(64, "BEQ re lui");

        // 6. JAL: luôn nhảy, không phụ thuộc rs1 = rs2.
        @(negedge clk);
        ex_branch = 0; ex_jump = 1;
        ex_pc = 32'd200; ex_imm = 32'd12;
        ex_rs1 = 32'd1; ex_rs2 = 32'd2;
        check_next(212, "JAL khong phu thuoc rs1 = rs2");

        @(negedge clk);
        ex_pc = 32'd100; ex_imm = -32'd20;
        check_next(80, "JAL nhay lui");

        // 7. Nhảy và stall cùng lúc: nhảy thắng.
        @(negedge clk); hold_pc = 1;
        ex_pc = 32'd100; ex_imm = -32'd20;
        check_next(80, "nhay duoc uu tien hon stall");

        // 8. Ô trống ở EX (ex_valid = 0) mang JAL rồi BEQ: không được nhảy, PC + 4.
        @(negedge clk); hold_pc = 0; ex_valid = 0;
        #1;
        if (dut.redirect_E !== 1'b0) $fatal(1, "FAIL: ô trống ở EX không được nhảy");
        check_next(84, "bo qua JAL o o trong");

        @(negedge clk);
        ex_jump = 0; ex_branch = 1; ex_rs2 = ex_rs1;
        check_next(88, "bo qua BEQ o o trong");

        // 9. Reset và nhảy cùng lúc: reset đồng bộ nên đợi cạnh lên, rồi thắng nhảy (PC = 0).
        @(negedge clk);
        ex_valid = 1; rst = 1;
        #1;
        check_pc(88, "reset dong bo cho canh len");
        check_next(0, "reset duoc uu tien hon nhay");

        @(negedge clk);
        rst = 0; ex_branch = 0; ex_jump = 0;
        check_next(4, "lay lenh tuan tu sau reset");
        $display("PASS tb_pipeline_pc: %0d kiểm tra PC", checks);
        $finish;
    end

    // Báo lỗi nếu treo.
    initial begin
        #1000;
        $fatal(1, "FAIL: kiểm thử PC hết thời gian");
    end
endmodule
