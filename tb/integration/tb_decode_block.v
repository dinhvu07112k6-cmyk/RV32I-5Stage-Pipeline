`timescale 1ns/1ps

// Khối ID: IF/ID + Control Unit + Register File + Imm Generator + ID/EX. Testbench giả làm IF và WB.
// Kiểm: lệnh tới EX sau 2 cạnh lên với đúng toán hạng, imm, rd, điều khiển; ô trống có ctrl_E = 0.
// Sóng: simulation/vcd/tb_decode_block.vcd. x1 = 10, x2 = -3, x3 = 7.
//   ctrl_E = {reg_write, alu_src, alu_ctrl, mem_read, mem_write, result_src, branch, jump}
//   sau cạnh   pc_E   rs1_value_E  rs2_value_E  imm_E      rd_E  ctrl_E
//   75 ns      0x08   0x0000000A   0xFFFFFFFD   0          3     0x800   add
//   85 ns      0x0C   0            0            0xFFFFFFFD 2     0xC00   addi
//   95 ns      0x10   0x0000000A   0xFFFFFFFD   0          4     0x840   sub
//   105 ns     0x14   0            0            4          14    0xC24   lw
//   115 ns     0x18   0            7            4          4     0x410   sw  (rd_E là bit imm, bỏ qua)
//   125 ns     0x1C   0            7            8          8     0x042   beq (rd_E là bit imm, bỏ qua)
//   135 ns     0x20   0            0            8          16    0x809   jal
//   145 ns     valid_E = 0, ctrl_E = 0                                  ô trống
module tb_decode_block;
    //==================== Tín hiệu ====================
    // Testbench giả làm IF (valid_F, pc_F, instr_F) và WB (wb_*).
    reg         clk = 0, rst = 1, valid_F = 0, wb_en = 0;
    reg  [31:0] pc_F = 0, instr_F = 0, wb_data = 0;
    reg  [4:0]  wb_rd = 0;
    // dec_*: đầu ra Control Unit, chưa chặn theo valid_D.
    wire        valid_D, dec_alu_src, dec_branch, dec_jump, dec_mem_read, dec_mem_write, dec_reg_write;
    wire [31:0] pc_D, instr_D, rs1_value_D, rs2_value_D, imm_D;
    wire [3:0]  dec_alu_ctrl;
    wire [1:0]  dec_result_src;
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    // Gom 12 bit điều khiển để so nhanh trên sóng.
    wire [11:0] ctrl_E = {reg_write_E, alu_src_E, alu_ctrl_E, mem_read_E, mem_write_E,
                          result_src_E, branch_E, jump_E};

    //==================== Khối ID ====================
    pipe_if_id u_if_id (.clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0), .valid_F(valid_F), .pc_F(pc_F), .instr_F(instr_F),
                        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D));
    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(dec_alu_src), .alu_ctrl(dec_alu_ctrl), .branch(dec_branch), .jump(dec_jump),
        .mem_read(dec_mem_read), .mem_write(dec_mem_write),
        .reg_write(dec_reg_write), .result_src(dec_result_src));
    register_file u_rf (.clk(clk), .rst(rst), .rs1(instr_D[19:15]), .rs2(instr_D[24:20]),
                        .rd(wb_rd), .write_data(wb_data), .reg_write(wb_en),
                        .read_data1(rs1_value_D), .read_data2(rs2_value_D));
    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));
    // ID/EX: điều khiển AND với valid_D để ô trống không ghi, không nhảy.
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

    always #5 clk = ~clk;

    //==================== Kịch bản ====================
    initial begin
        $dumpfile("simulation/vcd/tb_decode_block.vcd");
        $dumpvars(0, tb_decode_block);
        // Giả WB ghi sẵn toán hạng.
        #20 rst = 0; wb_en = 1; wb_rd = 1; wb_data = 32'd10;      // WB ghi x1 = 10
        #10 wb_rd = 2; wb_data = 32'hFFFFFFFD;                     //        x2 = -3
        #10 wb_rd = 3; wb_data = 32'd7;                            //        x3 = 7
        #10 wb_en = 0;
        // Giả IF đưa mỗi chu kỳ một lệnh.
        #10 valid_F = 1; pc_F = 32'h08; instr_F = 32'h002081b3;    // add  x3, x1, x2
        #10 pc_F = 32'h0C; instr_F = 32'hffd00113;                 // addi x2, x0, -3
        #10 pc_F = 32'h10; instr_F = 32'h40208233;                 // sub  x4, x1, x2
        #10 pc_F = 32'h14; instr_F = 32'h00402703;                 // lw   x14, 4(x0)
        #10 pc_F = 32'h18; instr_F = 32'h00302223;                 // sw   x3, 4(x0)
        #10 pc_F = 32'h1C; instr_F = 32'h00370463;                 // beq  x14, x3, +8
        #10 pc_F = 32'h20; instr_F = 32'h0080086f;                 // jal  x16, +8
        #10 valid_F = 0; pc_F = 32'h24; instr_F = 32'h002081b3;    // ô trống mang lệnh add
        #40 $finish;                                               // chờ lệnh cuối tới EX
    end
endmodule
