`timescale 1ns/1ps

// Chạy chương trình không chèn NOP trên cpu_pipeline thật, kiểm forwarding, stall, flush mỗi chu kỳ
// và kết quả cuối so với ISA.
// ĐÚNG: "PASS tb_cpu_pipeline_hazards: 208 kiểm tra, 6 lần stall, 7 lần nhảy".
// SAI: dừng ở "FAIL <trường hợp>: mong đợi ..., thực tế ...".
module tb_cpu_pipeline_hazards;
    reg clk = 0;
    reg rst = 1;
    reg monitor = 0;            // 1: bật kiểm tra từng chu kỳ
    always #5 clk = ~clk;
    wire [31:0] pc_F;
    cpu_pipeline dut (.clk(clk), .rst(rst), .pc_F(pc_F));

    //==================== Biến đếm và giá trị lưu tạm ====================
    integer stalls = 0;
    integer redirects = 0;
    integer checks = 0;
    integer index;
    reg [31:0] expected_registers [0:31];
    reg [31:0] old_pc, old_pc_D, old_instr_D, expected_pc;   // trạng thái ngay trước cạnh lên
    reg old_stall, old_redirect, old_valid_E;

    task check_word;
        input [31:0] actual;
        input [31:0] expected;
        input [8*48-1:0] description;
        begin
            if (actual !== expected)
                $fatal(1, "FAIL %0s: mong đợi %h, thực tế %h", description, expected, actual);
            checks = checks + 1;
        end
    endtask

    //==================== Kiểm tra từng chu kỳ ====================
    // old_*: trạng thái ngay tại cạnh lên (chưa đổi); sau #1 so trạng thái mới.
    always @(posedge clk) begin
        if (monitor && !rst) begin
            old_pc = pc_F;
            old_pc_D = dut.pc_D;
            old_instr_D = dut.instr_D;
            old_stall = dut.stall_F;
            old_redirect = dut.redirect_E;
            old_valid_E = dut.valid_E;
            if ((old_stall !== 1'b0 && old_stall !== 1'b1) ||
                (old_redirect !== 1'b0 && old_redirect !== 1'b1))
                $fatal(1, "FAIL: tín hiệu điều khiển pipeline không xác định (x/z)");
            expected_pc = old_redirect ? dut.target_E :
                          old_stall ? old_pc : old_pc + 32'd4;
            if (old_stall) stalls = stalls + 1;
            if (old_redirect) redirects = redirects + 1;
            #1;
            check_word(pc_F, expected_pc, "PC tiep theo");
            // Stall: ID đứng yên, EX nhận ô trống.
            if (old_stall && !old_redirect) begin
                check_word(dut.pc_D, old_pc_D, "stall giu PC o ID");
                check_word(dut.instr_D, old_instr_D, "stall giu lenh o ID");
                check_word(dut.valid_E, 0, "stall chen o trong vao EX");
            end
            // Nhảy: xóa IF/ID, ID/EX; lệnh nhảy đi tiếp.
            if (old_redirect) begin
                check_word(dut.valid_D, 0, "nhay xoa IF/ID");
                check_word(dut.valid_E, 0, "nhay xoa ID/EX");
                check_word(dut.valid_M, old_valid_E, "nhay giu lenh o EX di tiep sang MEM");
            end
        end
    end

    //==================== Kịch bản ====================
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("simulation/cpu_pipeline_hazards.vcd");
            $dumpvars(0, tb_cpu_pipeline_hazards);
        end
        #1;
        $readmemh("programs/cpu_pipeline_hazards.hex", dut.u_imem.memory, 0, 64);
        @(posedge clk); #2;
        check_word(pc_F, 0, "PC sau reset ban dau");
        @(negedge clk); rst = 0;

        // Reset giữa lúc stall: phải xóa valid, quyền ghi và 32 thanh ghi.
        wait (dut.stall_F === 1'b1);
        @(negedge clk); rst = 1;
        @(posedge clk); #2;
        check_word(pc_F, 0, "PC sau reset giua luc stall");
        check_word({dut.valid_D, dut.valid_E, dut.valid_M, dut.valid_W}, 0,
                   "reset xoa valid cua moi tang");
        check_word(dut.wb_write_en, 0, "reset chan ghi thanh ghi");
        check_word(dut.store_en, 0, "reset chan ghi RAM");
        for (index = 0; index < 32; index = index + 1)
            check_word(dut.u_rf.registers[index], 0, "reset xoa thanh ghi");
        // Chạy lại, bật kiểm tra từng chu kỳ.
        @(negedge clk); rst = 0; monitor = 1;

        // Lệnh cuối ghi memory[63] = 16; chờ thêm 8 chu kỳ.
        wait (dut.u_dmem.memory[63] === 32'd16);
        repeat (8) @(negedge clk);
        monitor = 0;

        // Kết quả đúng theo ISA.
        expected_registers[0] = 0;
        expected_registers[1] = 7;
        expected_registers[2] = 14;
        expected_registers[3] = 7;
        expected_registers[4] = 6;
        expected_registers[5] = 25;
        expected_registers[6] = 7;
        expected_registers[7] = 1;
        expected_registers[8] = 14;
        expected_registers[9] = 7;
        expected_registers[10] = 3;
        expected_registers[11] = 11;
        expected_registers[12] = 1;
        expected_registers[13] = 32'hffffffff;
        expected_registers[14] = 1;
        expected_registers[15] = 11;
        expected_registers[16] = 18;
        expected_registers[17] = 18;
        expected_registers[18] = 12;
        expected_registers[19] = 7;
        expected_registers[20] = 0;
        expected_registers[21] = 0;
        expected_registers[22] = 140;
        expected_registers[23] = 141;
        expected_registers[24] = 4;
        expected_registers[25] = 6;
        expected_registers[26] = 8;
        expected_registers[27] = 10;
        expected_registers[28] = 5;
        expected_registers[29] = 184;
        expected_registers[30] = 7;
        expected_registers[31] = 16;
        for (index = 0; index < 32; index = index + 1) begin
            if (dut.u_rf.registers[index] !== expected_registers[index])
                $fatal(1, "FAIL x%0d: mong đợi %h, thực tế %h", index,
                       expected_registers[index], dut.u_rf.registers[index]);
            checks = checks + 1;
        end
        // memory[4], [7] chỉ bị ghi khi xử lý hazard sai.
        check_word(dut.u_dmem.memory[0], 11, "du lieu SW duoc chuyen tiep");
        check_word(dut.u_dmem.memory[1], 18, "ket qua ALU sau load-use");
        check_word(dut.u_dmem.memory[2], 18, "du lieu SW sau load-use");
        check_word(dut.u_dmem.memory[3], 7, "dia chi SW duoc chuyen tiep");
        check_word(dut.u_dmem.memory[4], 0, "SW tren duong sai bi chan");
        check_word(dut.u_dmem.memory[5], 4, "SW ghi dia chi cho load-use");
        check_word(dut.u_dmem.memory[6], 25, "load-use qua rs2 R-type va rs1 SW");
        check_word(dut.u_dmem.memory[7], 0, "dia chi SW khong lay x6 cu");
        check_word(stalls, 6, "chi stall khi that su co load-use");
        check_word(redirects, 7, "so lan BEQ re va JAL");
        $display("PASS tb_cpu_pipeline_hazards: %0d kiểm tra, %0d lần stall, %0d lần nhảy",
                 checks, stalls, redirects);
        $finish;
    end

    // Báo lỗi nếu treo.
    initial begin
        #10000;
        $fatal(1, "FAIL: kiểm thử hazard hết thời gian");
    end
endmodule
