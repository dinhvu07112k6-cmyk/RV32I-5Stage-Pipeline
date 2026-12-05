`timescale 1ns/1ps

// Giữa các khối IF -> ID -> EX, có vòng rẽ nhánh EX -> PC (nối giống cpu_pipeline.v, chưa có MEM, WB).
// Mục tiêu: chứng minh vòng điều khiển EX -> PC -> IF -> ID -> EX khép kín: lệnh nhảy ở EX đổi
//   được dòng lệnh, và có đúng 2 lệnh lấy nhầm (cơ sở để thiết kế flush). Bắt lỗi vòng phản hồi
//   nối sai hoặc lệch chu kỳ.
// Testbench KHÔNG nối control_flush_unit (flush_D = flush_E = 0) để thấy rõ 2 lệnh lấy nhầm sau
// lệnh nhảy. Trong cpu_pipeline 2 lệnh đó bị xóa: xem tb_control_flush_unit, tb_cpu_pipeline_hazards.
// Xem: simulation/vcd/tb_front_end_link.vcd
//
// Chương trình (x1 = 100, x2 = 200, x3 = 200 nạp sẵn):
//   0x00 addi x5, x1, 7      -> alu_result_E = 107 (tới EX sau 2 chu kỳ)
//   0x04 add  x6, x1, x2     -> alu_result_E = 300
//   0x08 beq  x2, x3, +16    -> redirect_E = 1, target_E = 0x18
//   0x0C addi x7, x0, 1      (sai đường, vẫn tới EX vì testbench không flush)
//   0x10 addi x8, x0, 2      (sai đường, vẫn tới EX vì testbench không flush)
//   0x14 addi x9, x0, 3      (không bao giờ tới EX)
//   0x18 beq  x1, x2, +8     -> redirect_E = 0
//   0x1C jal  x10, -28       -> redirect_E = 1, target_E = 0x00, pc_plus4_E = 0x20; chương trình lặp lại
//
// Sóng ĐÚNG (kéo pc_F, pc_D, valid_E, pc_E, rs1_value_E, rs2_value_E, alu_result_E, redirect_E,
// target_E; đọc ngay sau mỗi cạnh lên):
//   sau cạnh   pc_F   pc_E   alu_result_E   redirect_E  target_E
//   25 ns      0x08   0x00   0x6B (107)     0
//   35 ns      0x0C   0x04   0x12C (300)    0
//   45 ns      0x10   0x08   0              1           0x18     <- beq rẽ
//   55 ns      0x18   0x0C   1              0                    <- lấy nhầm 1 (pc_F đã về đích)
//   65 ns      0x1C   0x10   2              0                    <- lấy nhầm 2
//   75 ns      0x20   0x18   0xFFFFFF9C     0                    <- beq không rẽ (100 - 200)
//   85 ns      0x24   0x1C   -              1           0x00     <- jal
//   95 ns      0x00   0x20   (lấy nhầm)     0
//   105 ns     0x04   0x24   (lấy nhầm)     0
//   115 ns     0x08   0x00   0x6B           0                    <- vòng 2 lặp lại y hệt
//   Quy tắc: sau mỗi lần redirect_E = 1, đúng 2 lệnh lấy nhầm tới EX, rồi pc_E = target_E.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - Sau 45 ns pc_F vẫn tăng 0x14, 0x18... (không nhảy) -> vòng EX -> PC chưa nối (pc_next).
//   - Số lệnh lấy nhầm khác 2 (1 hoặc 3)                -> redirect lệch chu kỳ (qua thêm/thiếu một thanh ghi).
//   - target_E = 0x1C hoặc khác pc_E + imm              -> tính đích bằng PC của tầng khác.
//   - alu_result_E ở 25 ns = 7 thay vì 107              -> x1 = 0: nạp thanh ghi trước khi nhả reset.
//   - Sau jal pc_F không về 0x00                        -> imm âm của JAL sai (không mở rộng dấu).
//   - redirect_E = 1 ở pc_E = 0x18 (100 != 200)         -> so sánh nhánh sai.
module tb_front_end_link;
    //==================== Tín hiệu ====================
    // Testbench chỉ điều khiển clk, rst; mọi tín hiệu khác do các module nối với nhau tạo ra.
    reg         clk = 0, rst = 1;
    wire [31:0] pc_F, instr_F, pc_next, pc_D, instr_D;              // IF và IF/ID
    // ID: dec_* là đầu ra Control Unit, chưa chặn theo valid_D.
    wire        valid_D, dec_alu_src, dec_branch, dec_jump, dec_mem_read, dec_mem_write, dec_reg_write;
    wire [3:0]  dec_alu_ctrl;
    wire [1:0]  dec_result_src;
    wire [31:0] rs1_value_D, rs2_value_D, imm_D;
    // EX: đầu ra ID/EX và kết quả EX. redirect_E, target_E quay ngược về IF để đổi PC.
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, redirect_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;

    //==================== IF ====================
    // Vòng phản hồi EX -> IF: lệnh ở EX nhảy thì PC tiếp theo là target_E, không thì PC + 4.
    assign pc_next = (valid_E && redirect_E) ? target_E : pc_F + 32'd4;

    pc u_pc (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));

    instruction_memory u_imem (.addr(pc_F), .instr(instr_F));

    // Không stall, không flush (nối 0): 2 lệnh lấy nhầm sau lệnh nhảy vẫn đi tiếp tới EX.
    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0),
        .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    //==================== ID ====================
    // Cắt trường lệnh: opcode [6:0], rd [11:7], funct3 [14:12], rs1 [19:15], rs2 [24:20], funct7 [31:25].
    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(dec_alu_src), .alu_ctrl(dec_alu_ctrl),
        .branch(dec_branch), .jump(dec_jump),
        .mem_read(dec_mem_read), .mem_write(dec_mem_write),
        .reg_write(dec_reg_write), .result_src(dec_result_src)
    );

    register_file u_rf (
        .clk(clk), .rst(rst),
        .rs1(instr_D[19:15]), .rs2(instr_D[24:20]),
        .rd(5'd0), .write_data(32'd0), .reg_write(1'b0),   // chưa nối WB
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );

    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));

    // ID/EX: không flush. Bit điều khiển AND với valid_D để ô trống không ghi, không nhảy.
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(1'b0), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(instr_D[11:7]), .rs1_D(instr_D[19:15]), .rs2_D(instr_D[24:20]),
        .alu_src_D(valid_D && dec_alu_src), .branch_D(valid_D && dec_branch),
        .jump_D(valid_D && dec_jump), .mem_read_D(valid_D && dec_mem_read),
        .mem_write_D(valid_D && dec_mem_write), .reg_write_D(valid_D && dec_reg_write),
        .alu_ctrl_D(valid_D ? dec_alu_ctrl : 4'd0),
        .result_src_D(valid_D ? dec_result_src : 2'd0),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    //==================== EX ====================
    // Tính kết quả ALU và quyết định nhảy (redirect_E, target_E). Chưa có MEM, WB phía sau.
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Kịch bản ====================
    initial begin
        $dumpfile("simulation/vcd/tb_front_end_link.vcd");
        $dumpvars(0, tb_front_end_link);
        // Bước 1: nạp chương trình (mã máy) vào Instruction Memory, ô i = địa chỉ 4 x i.
        // Chờ 1 ns để Instruction Memory gán NOP cho mọi ô xong rồi mới ghi đè.
        #1;
        u_imem.memory[0] = 32'h00708293;   // addi x5, x1, 7
        u_imem.memory[1] = 32'h00208333;   // add  x6, x1, x2
        u_imem.memory[2] = 32'h00310863;   // beq  x2, x3, +16
        u_imem.memory[3] = 32'h00100393;   // addi x7, x0, 1
        u_imem.memory[4] = 32'h00200413;   // addi x8, x0, 2
        u_imem.memory[5] = 32'h00300493;   // addi x9, x0, 3
        u_imem.memory[6] = 32'h00208463;   // beq  x1, x2, +8
        u_imem.memory[7] = 32'hfe5ff56f;   // jal  x10, -28
        // Bước 2: nhả reset để PC bắt đầu chạy từ 0x00.
        #9 rst = 0;                        // t = 10; Register File bị xóa khi reset nên nạp sau
        // Bước 3: nạp sẵn toán hạng (chưa có WB nên không lệnh nào ghi được thanh ghi).
        // x2 = x3 để beq x2, x3 rẽ; x1 != x2 để beq x1, x2 không rẽ.
        u_rf.registers[1] = 32'd100;
        u_rf.registers[2] = 32'd200;
        u_rf.registers[3] = 32'd200;
        // Bước 4: để CPU tự chạy; jal ở 0x1C nhảy về 0x00 nên chương trình lặp lại.
        #140 $finish;
    end
endmodule
