`timescale 1ns/1ps

// Khối IF: PC + MUX chọn PC tiếp theo + Instruction Memory + IF/ID (nối giống cpu_pipeline.v).
// Mục tiêu: chứng minh PC, Instruction Memory và IF/ID chạy cùng nhau: IF/ID nhận đúng cặp
//   (PC, lệnh) của cùng một chu kỳ, redirect đổi PC đúng ở chu kỳ sau. Bắt lỗi PC và lệnh lệch
//   nhau 1 chu kỳ, MUX chọn PC nối sai.
// Testbench đóng vai EX (tự đưa redirect_E, target_E). Xem: simulation/vcd/tb_fetch_block.vcd
// Chỉ xem riêng đường IF: stall_D = flush_D = 0 cố định, không có load_use_stall_unit,
// control_flush_unit. Stall/flush ở IF/ID được kiểm trong tb_pipe_if_id (unit), tb_pipeline_pc,
// tb_cpu_pipeline_hazards.
//
// Mong đợi trên sóng:
//   - Khi reset: pc_F = 0, valid_D = 0.
//   - Sau reset: pc_F = 0x04, 0x08...; IF/ID nhận (pc, lệnh) của chu kỳ trước.
//   - redirect_E = 1 (target 0x40): chu kỳ sau pc_F = 0x40, nhưng lệnh 0x08 vẫn vào IF/ID
//     (testbench giữ flush_D = 0; trong cpu_pipeline lệnh này bị control_flush_unit xóa).
//   - Sau đó pc_F = 0x44, pc_D = 0x40, instr_D = 0x00302023.
//
// Sóng ĐÚNG (kéo clk, rst, redirect_E, pc_next, pc_F, instr_F, pc_D, instr_D; đọc ngay sau mỗi cạnh lên):
//   sau cạnh   pc_F   instr_F    pc_D   instr_D
//   25 ns      0x04   00a00113   0x00   00500093
//   35 ns      0x08   002081b3   0x04   00a00113
//   45 ns      0x40   00302023   0x08   002081b3   <- 40 ns redirect_E = 1: pc_next = 0x40 ngay,
//   55 ns      0x44   00000013   0x40   00302023      nhưng pc_F chờ tới cạnh 45 ns mới đổi
//   Quy tắc: (pc_D, instr_D) luôn là đúng cặp (pc_F, instr_F) của chu kỳ trước.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - pc_F đổi ngay lúc 40 ns (giữa chu kỳ)             -> PC không chốt theo cạnh lên.
//   - Sau cạnh 45 ns pc_F = 0x0C thay vì 0x40            -> MUX chọn PC nối sai, redirect_E không tới PC.
//   - pc_F tăng 1 thay vì 4, hoặc đứng yên sau reset     -> pc_next nối sai (PC + 1, hoặc rst bị giữ).
//   - pc_D = 0x04 mà instr_D = 00500093 (lệnh của 0x00) -> PC và lệnh lệch nhau 1 chu kỳ trong IF/ID.
//   - pc_D = pc_F cùng lúc                              -> IF/ID không chốt, đầu ra nối thẳng đầu vào.
//   - instr_F = 00000013 ở 0x00..0x08                   -> chương trình chưa nạp (nạp trước khi NOP khởi tạo).
module tb_fetch_block;
    //==================== Tín hiệu ====================
    // reg: testbench tự điều khiển (giả làm tầng EX). wire: đầu ra của các module.
    reg         clk = 0, rst = 1, redirect_E = 0;   // redirect_E = 1: EX yêu cầu nhảy
    reg  [31:0] target_E = 0;                       // địa chỉ đích khi nhảy
    wire [31:0] pc_F, instr_F;                      // tầng IF: PC hiện tại và lệnh đọc ở PC đó
    wire [31:0] pc_D, instr_D;                      // tầng ID: cặp (PC, lệnh) đã chốt trong IF/ID
    wire        valid_D;                            // 1: ID đang giữ lệnh thật, 0: ô trống

    //==================== Khối IF ====================
    // MUX chọn PC tiếp theo: nhảy thì lấy target_E, không thì PC + 4 (giống cpu_pipeline.v).
    wire [31:0] pc_next = redirect_E ? target_E : pc_F + 32'd4;
    // PC chốt pc_next ở cạnh lên; Instruction Memory đọc tổ hợp lệnh tại pc_F.
    pc                 u_pc    (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem  (.addr(pc_F), .instr(instr_F));
    // IF/ID: không stall, không flush (nối 0) để chỉ xem đường IF; mọi lệnh lấy ra đều hợp lệ.
    pipe_if_id         u_if_id (.clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0), .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
                                .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D));

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Kịch bản ====================
    initial begin
        $dumpfile("simulation/vcd/tb_fetch_block.vcd");
        $dumpvars(0, tb_fetch_block);
        // Chờ 1 ns để Instruction Memory gán NOP cho mọi ô xong rồi mới nạp chương trình.
        #1;
        u_imem.memory[0]  = 32'h00500093;   // 0x00: addi x1, x0, 5
        u_imem.memory[1]  = 32'h00a00113;   // 0x04: addi x2, x0, 10
        u_imem.memory[2]  = 32'h002081b3;   // 0x08: add  x3, x1, x2
        u_imem.memory[16] = 32'h00302023;   // 0x40: sw   x3, 0(x0)  (ô 16 = địa chỉ 16 x 4)
        // Nhả reset: các cạnh lên 25, 35 ns đưa pc_F lên 0x04, 0x08.
        #19 rst = 0;                        // t = 20
        // Giả lệnh ở EX nhảy tới 0x40: pc_next đổi ngay, pc_F đổi ở cạnh lên 45 ns.
        #20 redirect_E = 1; target_E = 32'h40;   // t = 40, lúc pc_F = 0x08
        // Chỉ nhảy 1 chu kỳ, sau đó lấy lệnh tuần tự 0x44, 0x48...
        #10 redirect_E = 0;
        #30 $finish;
    end
endmodule
