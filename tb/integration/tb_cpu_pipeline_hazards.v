`timescale 1ns/1ps

// Chạy chương trình không sắp lịch (không chèn NOP) trên CPU thật, không dùng force/release.
// Mục tiêu: chứng minh forwarding, stall và flush phối hợp đúng trong CPU thật: chương trình
//   không chèn NOP chạy ra kết quả đúng ISA, chỉ stall khi thật sự cần, lệnh sai đường không ghi
//   gì. Bắt lỗi từng khối hazard đúng riêng lẻ nhưng nối vào CPU sai (ví dụ chọn nhầm nguồn đưa
//   vào load_use_stall_unit qua uses_rs1_D, uses_rs2_D).
//
// ĐÚNG: log có dòng "PASS tb_cpu_pipeline_hazards: 208 kiểm tra, 6 lần stall, 7 lần nhảy".
//   Trên sóng (chạy --vcd, kéo pc_F, dut.stall_F, dut.redirect_E, dut.forward_a_E, dut.forward_b_E,
//   dut.valid_D, dut.valid_E, dut.valid_M):
//   - stall_F = 1 đúng 1 chu kỳ mỗi lần: pc_F đứng yên, chu kỳ sau valid_E = 0 (ô trống).
//   - redirect_E = 1: chu kỳ sau valid_D = valid_E = 0 (2 lệnh lấy nhầm bị xóa), pc_F = đích.
//   - forward_a_E / forward_b_E = 10 khi lệnh ngay trước ghi thanh ghi đó, 01 khi cách 2 lệnh.
// SAI: mô phỏng dừng ở dòng "FAIL ...". Tra theo tên:
//   "PC tiep theo"                        -> PC chọn sai giữa nhảy / stall / PC + 4.
//   "stall giu PC o ID", "stall giu lenh o ID" -> stall_D không giữ IF/ID.
//   "stall chen o trong vao EX"           -> thiếu flush ID/EX khi load-use.
//   "nhay xoa IF/ID", "nhay xoa ID/EX"    -> control_flush_unit nối sai (flush_D, flush_E).
//   "nhay giu lenh o EX di tiep sang MEM" -> flush xóa nhầm cả lệnh nhảy (JAL không ghi được PC + 4).
//   "x<n>: mong đợi ..., thực tế ..."      -> kết quả sai: thường do forwarding chọn sai nguồn,
//                                            hoặc lệnh sai đường vẫn ghi thanh ghi.
//   "SW tren duong sai bi chan"           -> lệnh bị flush vẫn ghi RAM (store_en thiếu valid_M).
//   "load-use qua ...", "... sau load-use", "dia chi SW khong lay x6 cu"
//                                         -> stall load-use thiếu, hoặc uses_rs1_D / uses_rs2_D chọn nhầm nguồn.
//   "... duoc chuyen tiep"                -> forwarding_unit nối sai (chọn sai nguồn MEM/WB).
//   "chi stall khi that su co load-use"   -> số lần stall khác 6: stall thừa (chậm) hoặc thiếu (sai).
//   "so lan BEQ re va JAL"                -> số lần nhảy khác 7.
//   "reset ..."                           -> reset không xóa valid, quyền ghi hoặc thanh ghi.
//   "tín hiệu điều khiển ... không xác định (x/z)" -> có dây chưa nối (đỏ trên sóng).
//   "FAIL: ... hết thời gian"             -> chương trình không chạy tới lệnh cuối (kẹt stall hoặc nhảy sai).
module tb_cpu_pipeline_hazards;
    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    reg clk = 0;
    reg rst = 1;
    reg monitor = 0;            // 1: bật kiểm tra từng chu kỳ (khối always bên dưới)
    always #5 clk = ~clk;
    wire [31:0] pc_F;
    // CPU thật, đủ forwarding, stall, flush; testbench chỉ điều khiển clk, rst.
    cpu_pipeline dut (.clk(clk), .rst(rst), .pc_F(pc_F));

    //==================== Biến đếm và giá trị lưu tạm ====================
    integer stalls = 0;         // số chu kỳ có stall_F = 1
    integer redirects = 0;      // số lần nhảy (BEQ rẽ hoặc JAL)
    integer checks = 0;         // số lần kiểm tra đạt
    integer index;
    reg [31:0] expected_registers [0:31];               // giá trị đúng của x0..x31 khi chạy xong
    reg [31:0] old_pc, old_pc_D, old_instr_D, expected_pc;   // trạng thái ngay trước cạnh lên
    reg old_stall, old_redirect, old_valid_E;

    // check_word: so một giá trị với mong đợi; sai thì dừng bằng $fatal.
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
    // Đọc tín hiệu điều khiển trước cạnh lên, và trạng thái pipeline sau khi các phép gán non-blocking cập nhật.
    // Ngay tại cạnh lên các thanh ghi chưa kịp đổi, nên old_* là trạng thái của chu kỳ vừa qua.
    // Sau #1 thì thanh ghi đã đổi: so trạng thái mới với điều mà stall/redirect yêu cầu.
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
            // PC tiếp theo theo ưu tiên: nhảy > stall > PC + 4.
            expected_pc = old_redirect ? dut.target_E :
                          old_stall ? old_pc : old_pc + 32'd4;
            if (old_stall) stalls = stalls + 1;
            if (old_redirect) redirects = redirects + 1;
            #1;
            check_word(pc_F, expected_pc, "PC tiep theo");
            // Stall (load-use): lệnh ở ID đứng yên, EX nhận một ô trống.
            if (old_stall && !old_redirect) begin
                check_word(dut.pc_D, old_pc_D, "stall giu PC o ID");
                check_word(dut.instr_D, old_instr_D, "stall giu lenh o ID");
                check_word(dut.valid_E, 0, "stall chen o trong vao EX");
            end
            // Nhảy (flush): 2 lệnh lấy nhầm ở IF/ID và ID/EX bị xóa, lệnh nhảy vẫn đi tiếp.
            if (old_redirect) begin
                check_word(dut.valid_D, 0, "nhay xoa IF/ID");
                check_word(dut.valid_E, 0, "nhay xoa ID/EX");
                check_word(dut.valid_M, old_valid_E, "nhay giu lenh o EX di tiep sang MEM");
            end
        end
    end

    //==================== Kịch bản ====================
    initial begin
        // Chỉ ghi sóng khi chạy script với --vcd (truyền +vcd).
        if ($test$plusargs("vcd")) begin
            $dumpfile("simulation/cpu_pipeline_hazards.vcd");
            $dumpvars(0, tb_cpu_pipeline_hazards);
        end
        // Bước 1: nạp chương trình không chèn NOP (sau khi Instruction Memory gán NOP xong).
        #1;
        $readmemh("programs/cpu_pipeline_hazards.hex", dut.u_imem.memory, 0, 64);
        @(posedge clk); #2;
        check_word(pc_F, 0, "PC sau reset ban dau");
        @(negedge clk); rst = 0;

        // Bước 2: bật reset ngay lần stall load-use thật đầu tiên, rồi chạy lại từ PC 0.
        // Reset phải xóa sạch: valid mọi tầng, quyền ghi thanh ghi/RAM và 32 thanh ghi.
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
        // Bước 3: chạy lại toàn bộ chương trình, bật kiểm tra từng chu kỳ.
        @(negedge clk); rst = 0; monitor = 1;

        // Chương trình báo xong bằng lệnh cuối sw x31, 252(x0): RAM[252] (memory[63]) = 16.
        // Chờ thêm 8 chu kỳ cho các lệnh còn lại trong pipeline ghi về.
        wait (dut.u_dmem.memory[63] === 32'd16);
        repeat (8) @(negedge clk);
        monitor = 0;

        // Bước 4: so kết quả cuối với giá trị đúng theo ISA (như chạy từng lệnh một).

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
        // Các ô RAM do SW ghi. memory[4], memory[7] phải bằng 0: chỉ bị ghi khi CPU xử lý hazard sai.
        check_word(dut.u_dmem.memory[0], 11, "du lieu SW duoc chuyen tiep");
        check_word(dut.u_dmem.memory[1], 18, "ket qua ALU sau load-use");
        check_word(dut.u_dmem.memory[2], 18, "du lieu SW sau load-use");
        check_word(dut.u_dmem.memory[3], 7, "dia chi SW duoc chuyen tiep");
        check_word(dut.u_dmem.memory[4], 0, "SW tren duong sai bi chan");
        check_word(dut.u_dmem.memory[5], 4, "SW ghi dia chi cho load-use");
        check_word(dut.u_dmem.memory[6], 25, "load-use qua rs2 R-type va rs1 SW");
        check_word(dut.u_dmem.memory[7], 0, "dia chi SW khong lay x6 cu");
        // Đếm đúng số lần stall và nhảy: nhiều hơn là stall thừa, ít hơn là bỏ sót hazard.
        check_word(stalls, 6, "chi stall khi that su co load-use");
        check_word(redirects, 7, "so lan BEQ re va JAL");
        $display("PASS tb_cpu_pipeline_hazards: %0d kiểm tra, %0d lần stall, %0d lần nhảy",
                 checks, stalls, redirects);
        $finish;
    end

    // Chốt an toàn: nếu chương trình không chạy xong trong 10000 ns thì báo lỗi.
    initial begin
        #10000;
        $fatal(1, "FAIL: kiểm thử hazard hết thời gian");
    end
endmodule
