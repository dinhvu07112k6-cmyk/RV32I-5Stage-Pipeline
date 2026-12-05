`timescale 1ns/1ps

// Khối ID: IF/ID + Control Unit + Register File + Imm Generator + ID/EX (nối giống cpu_pipeline.v).
// Mục tiêu: chứng minh lệnh giải mã ở ID tới EX sau 2 cạnh lên, mang đúng toán hạng, immediate,
//   rd và bit điều khiển của chính nó; ô trống bị xóa hết điều khiển. Bắt lỗi cắt sai bit trường
//   lệnh khi nối, điều khiển của lệnh này đi cùng toán hạng của lệnh khác, quên chặn theo valid_D.
// Testbench đóng vai IF (đưa lệnh) và WB (ghi Register File). Xem: simulation/vcd/tb_decode_block.vcd
// Không có forwarding_unit, stall, flush: rs1/rs2 lấy thẳng từ Register File, stall_D = flush_D =
// flush_E = 0. Phần hazard được kiểm trong tb/unit/tb_*_unit.v và tb_cpu_pipeline_hazards.
// Mỗi lệnh xuất hiện ở các tín hiệu _E sau 2 cạnh lên. x1 = 10, x2 = -3, x3 = 7.
//
// Mong đợi ở EX (ctrl_E = {reg_write, alu_src, alu_ctrl, mem_read, mem_write, result_src, branch, jump}):
//   add  x3,x1,x2 : rs1=10, rs2=-3, rd=3        ctrl_E = 1_0_0000_0_0_00_0_0
//   addi x2,x0,-3 : imm=-3                      ctrl_E = 1_1_0000_0_0_00_0_0
//   sub  x4,x1,x2 :                             ctrl_E = 1_0_0001_0_0_00_0_0
//   lw   x14,4(x0): imm=4, rd=14                ctrl_E = 1_1_0000_1_0_01_0_0
//   sw   x3,4(x0) : imm=4, rs2=7                ctrl_E = 0_1_0000_0_1_00_0_0
//   beq  x14,x3,+8: imm=8                       ctrl_E = 0_0_0001_0_0_00_1_0
//   jal  x16,+8   : imm=8, rd=16                ctrl_E = 1_0_0000_0_0_10_0_1
//   ô trống (valid=0) mang lệnh add: valid_E = 0, ctrl_E = 0
//
// Sóng ĐÚNG (kéo valid_F, pc_F, instr_D, valid_E, pc_E, rs1_value_E, rs2_value_E, imm_E, rd_E,
// ctrl_E dạng Hex; đọc ngay sau mỗi cạnh lên):
//   sau cạnh   pc_E   rs1_value_E  rs2_value_E  imm_E      rd_E  ctrl_E
//   75 ns      0x08   0x0000000A   0xFFFFFFFD   0          3     0x800   add
//   85 ns      0x0C   0            0            0xFFFFFFFD 2     0xC00   addi
//   95 ns      0x10   0x0000000A   0xFFFFFFFD   0          4     0x840   sub
//   105 ns     0x14   0            0            4          14    0xC24   lw
//   115 ns     0x18   0            7            4          4     0x410   sw  (rd_E = bit imm, bỏ qua)
//   125 ns     0x1C   0            7            8          8     0x042   beq (rd_E = bit imm, bỏ qua)
//   135 ns     0x20   0            0            8          16    0x809   jal
//   145 ns     valid_E = 0, ctrl_E = 0                                  ô trống
//   Ô trống vẫn có thể mang số liệu cũ ở pc_E, rs1_value_E...: bình thường, vì ctrl_E = 0 nên vô hại.
//   lw ở 105 ns đọc rs1 = x0 nên rs1_value_E = 0; x14 chưa được ghi nên beq đọc rs1_value_E = 0.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - ctrl_E của một lệnh đi cùng pc_E/toán hạng của lệnh khác -> điều khiển và dữ liệu lệch chu kỳ.
//   - rd_E, rs1_value_E sai thanh ghi (vd add ra rd_E = 1)      -> cắt sai bit trường lệnh khi nối.
//   - imm_E của addi = 0x00000FFD thay vì 0xFFFFFFFD            -> Imm Generator không mở rộng dấu.
//   - rs1_value_E của add = 0 thay vì 10                        -> Register File chưa ghi được (wb_*).
//   - Ở 145 ns valid_E = 0 nhưng ctrl_E khác 0                  -> quên AND bit điều khiển với valid_D.
//   - ctrl_E sai ở vài bit (vd sub ra 0x800)                     -> Control Unit giải mã funct7 sai.
module tb_decode_block;
    //==================== Tín hiệu ====================
    // Testbench giả làm IF (valid_F, pc_F, instr_F) và WB (wb_en, wb_rd, wb_data ghi Register File).
    reg         clk = 0, rst = 1, valid_F = 0, wb_en = 0;
    reg  [31:0] pc_F = 0, instr_F = 0, wb_data = 0;
    reg  [4:0]  wb_rd = 0;
    // Tầng ID: lệnh trong IF/ID và kết quả giải mã (dec_* là đầu ra Control Unit, chưa chặn theo valid).
    wire        valid_D, dec_alu_src, dec_branch, dec_jump, dec_mem_read, dec_mem_write, dec_reg_write;
    wire [31:0] pc_D, instr_D, rs1_value_D, rs2_value_D, imm_D;
    wire [3:0]  dec_alu_ctrl;
    wire [1:0]  dec_result_src;
    // Tầng EX: đầu ra ID/EX, nơi so với giá trị mong đợi.
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    // Gom 12 bit điều khiển ở EX thành một tín hiệu để so nhanh trên sóng (xem bảng ở đầu file).
    wire [11:0] ctrl_E = {reg_write_E, alu_src_E, alu_ctrl_E, mem_read_E, mem_write_E,
                          result_src_E, branch_E, jump_E};

    //==================== Khối ID ====================
    // IF/ID: không stall, không flush (nối 0).
    pipe_if_id u_if_id (.clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0), .valid_F(valid_F), .pc_F(pc_F), .instr_F(instr_F),
                        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D));
    // Cắt trường lệnh theo khuôn RV32I: opcode [6:0], rd [11:7], funct3 [14:12],
    // rs1 [19:15], rs2 [24:20], funct7 [31:25].
    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(dec_alu_src), .alu_ctrl(dec_alu_ctrl), .branch(dec_branch), .jump(dec_jump),
        .mem_read(dec_mem_read), .mem_write(dec_mem_write),
        .reg_write(dec_reg_write), .result_src(dec_result_src));
    // Cổng đọc lấy rs1, rs2 từ lệnh; cổng ghi do testbench điều khiển (giả WB).
    register_file u_rf (.clk(clk), .rst(rst), .rs1(instr_D[19:15]), .rs2(instr_D[24:20]),
                        .rd(wb_rd), .write_data(wb_data), .reg_write(wb_en),
                        .read_data1(rs1_value_D), .read_data2(rs2_value_D));
    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));
    // ID/EX: không flush. Mọi bit điều khiển được AND với valid_D (giống cpu_pipeline.v),
    // để ô trống đi vào EX không ghi, không nhảy.
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(1'b0), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(instr_D[11:7]), .rs1_D(instr_D[19:15]), .rs2_D(instr_D[24:20]),
        .alu_src_D(valid_D && dec_alu_src), .branch_D(valid_D && dec_branch),
        .jump_D(valid_D && dec_jump), .mem_read_D(valid_D && dec_mem_read),
        .mem_write_D(valid_D && dec_mem_write), .reg_write_D(valid_D && dec_reg_write),
        .alu_ctrl_D(valid_D ? dec_alu_ctrl : 4'd0), .result_src_D(valid_D ? dec_result_src : 2'd0),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .imm_E(imm_E), .rd_E(rd_E), .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E));

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Kịch bản ====================
    // Mọi thay đổi xảy ra ở 20, 30, 40... ns (giữa hai cạnh lên) để ổn định trước khi chốt.
    initial begin
        $dumpfile("simulation/vcd/tb_decode_block.vcd");
        $dumpvars(0, tb_decode_block);
        // Bước 1: giả WB ghi sẵn toán hạng, mỗi chu kỳ một thanh ghi.
        #20 rst = 0; wb_en = 1; wb_rd = 1; wb_data = 32'd10;      // WB ghi x1 = 10
        #10 wb_rd = 2; wb_data = 32'hFFFFFFFD;                     //        x2 = -3
        #10 wb_rd = 3; wb_data = 32'd7;                            //        x3 = 7
        #10 wb_en = 0;
        // Bước 2: giả IF đưa mỗi chu kỳ một mã lệnh. Lệnh vào IF/ID ở cạnh lên kế tiếp,
        // vào ID/EX ở cạnh sau nữa: đọc kết quả ở các tín hiệu _E sau 2 cạnh lên.
        #10 valid_F = 1; pc_F = 32'h08; instr_F = 32'h002081b3;    // add  x3, x1, x2
        #10 pc_F = 32'h0C; instr_F = 32'hffd00113;                 // addi x2, x0, -3
        #10 pc_F = 32'h10; instr_F = 32'h40208233;                 // sub  x4, x1, x2
        #10 pc_F = 32'h14; instr_F = 32'h00402703;                 // lw   x14, 4(x0)
        #10 pc_F = 32'h18; instr_F = 32'h00302223;                 // sw   x3, 4(x0)
        #10 pc_F = 32'h1C; instr_F = 32'h00370463;                 // beq  x14, x3, +8
        #10 pc_F = 32'h20; instr_F = 32'h0080086f;                 // jal  x16, +8
        // Bước 3: ô trống vẫn mang mã lệnh add, nhưng valid_F = 0 nên tới EX phải có ctrl_E = 0.
        #10 valid_F = 0; pc_F = 32'h24; instr_F = 32'h002081b3;    // ô trống mang lệnh add
        #40 $finish;                                               // chờ lệnh cuối tới EX
    end
endmodule
