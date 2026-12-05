`timescale 1ns/1ps

// Khối EX: ID/EX + pipeline_execute + EX/MEM. Testbench đóng vai ID (đưa lệnh đã giải mã),
// Mục tiêu: chứng minh ID/EX, pipeline_execute và EX/MEM nối đúng: kết quả ALU, dữ liệu SW, PC + 4
//   và quyết định nhảy tới tầng sau đúng chu kỳ; ô trống không nhảy. Bắt lỗi tính đích nhảy bằng
//   PC của tầng khác, dữ liệu SW lấy nhầm rs1.
// mỗi chu kỳ một lệnh. Xem: simulation/vcd/tb_execute_block.vcd
// Không có forwarding_unit: rs1/rs2 đi thẳng từ ID/EX vào pipeline_execute; flush_E = 0.
// Lệnh tới EX sau 1 cạnh lên (xem redirect_E, target_E), tới EX/MEM sau 2 cạnh (xem alu_result_M).
//
// Mong đợi:
//   add  15 + 25          -> alu_result_M = 40, rd_M = 5
//   addi 15 + (-16)       -> alu_result_M = 0xFFFFFFFF
//   slt  -3 < 15          -> alu_result_M = 1
//   sw   addr 15 + 8      -> alu_result_M = 23, store_data_M = 25, mem_write_M = 1
//   beq  50 == 50, pc 0x100 + 20 -> redirect_E = 1, target_E = 0x114
//   beq  50 != 51         -> redirect_E = 0
//   jal  pc 0x28 - 0x24   -> redirect_E = 1, target_E = 0x04, pc_plus4_M = 0x2C
//   ô trống mang jal      -> redirect_E = 0, valid_M = 0
//
// Sóng ĐÚNG (kéo pc_E, alu_result_E, redirect_E, target_E, valid_M, alu_result_M, store_data_M,
// pc_plus4_M, rd_M, mem_write_M; đọc ngay sau mỗi cạnh lên):
//   sau cạnh   pc_E    alu_result_E  redirect_E  target_E   |  alu_result_M  khác ở MEM
//   35 ns      0x00    0x28 (40)     0           -          |
//   45 ns      0x04    0xFFFFFFFF    0           -          |  0x28          rd_M = 5
//   55 ns      0x08    1             0           -          |  0xFFFFFFFF    rd_M = 10
//   65 ns      0x0C    0x17 (23)     0           -          |  1             rd_M = 8
//   75 ns      0x100   0             1           0x114      |  0x17          store_data_M = 0x19, mem_write_M = 1
//   85 ns      0x100   0xFFFFFFFF    0           -          |
//   95 ns      0x28    0             1           0x04       |
//   105 ns     0x30    (ô trống)     0           -          |  pc_plus4_M = 0x2C, rd_M = 1
//   115 ns                                                  |  valid_M = 0
//   Quy tắc: alu_result_M luôn bằng alu_result_E của chu kỳ trước. target_E chỉ có ý nghĩa khi redirect_E = 1.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - alu_result_M ở 45 ns khác 0x28, hoặc bằng giá trị của lệnh khác -> EX/MEM nối sai hoặc lệch chu kỳ.
//   - slt ra 0 (55 ns)                         -> ALU so sánh không dấu (-3 thành số rất lớn).
//   - store_data_M = 0xF (15) thay vì 0x19      -> dữ liệu SW lấy nhầm rs1 thay vì rs2.
//   - target_E = 0x104 hoặc khác pc_E + imm     -> tính đích bằng PC + 4 hoặc PC của tầng khác.
//   - redirect_E = 1 ở 85 ns (50 != 51)        -> so sánh nhánh sai.
//   - redirect_E = 1 ở 105 ns (ô trống)        -> quên điều kiện valid_E khi nhảy.
//   - redirect_E = 0 ở 95 ns (jal)              -> JAL chỉ nhảy khi rs1 = rs2 (nhầm với BEQ).
module tb_execute_block;
    //==================== Tín hiệu ====================
    // reg _D: testbench giả làm tầng ID, đưa lệnh đã giải mã vào ID/EX.
    reg         clk = 0, rst = 1, valid_D = 0, alu_src_D = 0, branch_D = 0, jump_D = 0;
    reg         mem_read_D = 0, mem_write_D = 0, reg_write_D = 0;
    reg  [31:0] pc_D = 0, rs1_value_D = 0, rs2_value_D = 0, imm_D = 0;
    reg  [4:0]  rd_D = 0;
    reg  [3:0]  alu_ctrl_D = 0;
    reg  [1:0]  result_src_D = 0;
    // wire _E: lệnh đang ở EX (đầu ra ID/EX) và kết quả tính ở EX (alu_result_E, target_E, redirect_E).
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, redirect_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire [4:0]  rd_E, rd_M;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E, result_src_M;
    // wire _M: kết quả EX đã chốt vào EX/MEM, chuyển sang tầng MEM.
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M;

    //==================== Khối EX ====================
    // ID/EX: không flush. rs1_D, rs2_D (số hiệu thanh ghi) chỉ dùng cho forwarding nên nối 0.
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(1'b0), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D), .imm_D(imm_D), .rd_D(rd_D),
        .rs1_D(5'd0), .rs2_D(5'd0),
        .alu_src_D(alu_src_D), .branch_D(branch_D), .jump_D(jump_D), .mem_read_D(mem_read_D),
        .mem_write_D(mem_write_D), .reg_write_D(reg_write_D),
        .alu_ctrl_D(alu_ctrl_D), .result_src_D(result_src_D),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .imm_E(imm_E), .rd_E(rd_E), .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E));
    // EX (tổ hợp): ALU, so sánh rs1 == rs2 cho BEQ, tính đích PC + imm và PC + 4.
    // Không có forwarding_unit: rs1, rs2 lấy thẳng từ ID/EX.
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .imm_E(imm_E), .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E));
    // EX/MEM: chốt kết quả EX ở cạnh lên để đưa sang MEM.
    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst), .valid_E(valid_E), .alu_result_E(alu_result_E),
        .store_data_E(store_data_E), .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M));

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Task giả làm tầng ID ====================
    // Mỗi lần gọi: chờ 10 ns (1 chu kỳ) rồi đưa một lệnh đã giải mã vào đầu vào ID/EX.
    // Tham số:  v    = valid_D (0: ô trống)        pc  = pc_D
    //           a, b = giá trị rs1, rs2             imm = immediate     rd = thanh ghi đích
    //           ctrl = {alu_src, branch, jump, mem_read, mem_write, reg_write}
    //           op   = alu_ctrl (0 ADD, 1 SUB, 5 SLT...)
    //           rsrc = result_src (0 ALU, 1 dữ liệu LW, 2 PC + 4)
    // Phép gán ghép bit {..} = {..} chia 146 bit vế phải vào đúng từng tín hiệu ở vế trái.
    task id(input v, input [31:0] pc, a, b, imm, input [4:0] rd, input [5:0] ctrl,
            input [3:0] op, input [1:0] rsrc);
        #10 {valid_D, pc_D, rs1_value_D, rs2_value_D, imm_D, rd_D,
             alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D,
             alu_ctrl_D, result_src_D} = {v, pc, a, b, imm, rd, ctrl, op, rsrc};
    endtask

    //==================== Kịch bản ====================
    // Lệnh đầu được đưa vào ở 30 ns, các lệnh sau cách nhau 10 ns (luôn ở cạnh xuống).
    // Mỗi lệnh: tới EX ở cạnh lên kế tiếp, tới EX/MEM ở cạnh lên sau đó.
    initial begin
        $dumpfile("simulation/vcd/tb_execute_block.vcd");
        $dumpvars(0, tb_execute_block);
        #20 rst = 0;
        //  v  pc      rs1           rs2  imm           rd  ctrl       alu  rsrc
        id(1, 32'h00, 15,           25,  0,            5,  6'b000001, 0,   0);  // add
        id(1, 32'h04, 15,           99,  32'hFFFFFFF0, 10, 6'b100001, 0,   0);  // addi -16
        id(1, 32'h08, 32'hFFFFFFFD, 15,  0,            8,  6'b000001, 5,   0);  // slt
        id(1, 32'h0C, 15,           25,  8,            0,  6'b100010, 0,   0);  // sw
        id(1, 32'h100, 50,          50,  20,           0,  6'b010000, 1,   0);  // beq rẽ
        id(1, 32'h100, 50,          51,  20,           0,  6'b010000, 1,   0);  // beq không rẽ
        id(1, 32'h28, 0,            0,   32'hFFFFFFDC, 1,  6'b001001, 0,   2);  // jal
        id(0, 32'h30, 0,            0,   8,            0,  6'b001000, 0,   0);  // ô trống mang jal
        id(0, 0,      0,            0,   0,            0,  6'b000000, 0,   0);  // ô trống, kết thúc
        #30 $finish;                                                             // chờ lệnh cuối tới MEM
    end
endmodule
