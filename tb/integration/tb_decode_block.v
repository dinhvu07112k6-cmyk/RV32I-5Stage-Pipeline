`timescale 1ns/1ps

// Khối ID: IF/ID + Control Unit + Register File + Imm Generator + ID/EX (nối giống cpu_pipeline.v).
// Testbench đóng vai IF (đưa lệnh) và WB (ghi Register File). Xem: simulation/vcd/tb_decode_block.vcd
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
module tb_decode_block;
    reg         clk = 0, rst = 1, valid_F = 0, wb_en = 0;
    reg  [31:0] pc_F = 0, instr_F = 0, wb_data = 0;
    reg  [4:0]  wb_rd = 0;
    wire        valid_D, dec_alu_src, dec_branch, dec_jump, dec_mem_read, dec_mem_write, dec_reg_write;
    wire [31:0] pc_D, instr_D, rs1_value_D, rs2_value_D, imm_D;
    wire [3:0]  dec_alu_ctrl;
    wire [1:0]  dec_result_src;
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    wire [11:0] ctrl_E = {reg_write_E, alu_src_E, alu_ctrl_E, mem_read_E, mem_write_E,
                          result_src_E, branch_E, jump_E};

    pipe_if_id u_if_id (.clk(clk), .rst(rst), .valid_F(valid_F), .pc_F(pc_F), .instr_F(instr_F),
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
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(instr_D[11:7]),
        .alu_src_D(valid_D && dec_alu_src), .branch_D(valid_D && dec_branch),
        .jump_D(valid_D && dec_jump), .mem_read_D(valid_D && dec_mem_read),
        .mem_write_D(valid_D && dec_mem_write), .reg_write_D(valid_D && dec_reg_write),
        .alu_ctrl_D(valid_D ? dec_alu_ctrl : 4'd0), .result_src_D(valid_D ? dec_result_src : 2'd0),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .imm_E(imm_E), .rd_E(rd_E), .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E));

    always #5 clk = ~clk;

    initial begin
        $dumpfile("simulation/vcd/tb_decode_block.vcd");
        $dumpvars(0, tb_decode_block);
        #20 rst = 0; wb_en = 1; wb_rd = 1; wb_data = 32'd10;      // WB ghi x1 = 10
        #10 wb_rd = 2; wb_data = 32'hFFFFFFFD;                     //        x2 = -3
        #10 wb_rd = 3; wb_data = 32'd7;                            //        x3 = 7
        #10 wb_en = 0;
        #10 valid_F = 1; pc_F = 32'h08; instr_F = 32'h002081b3;    // add  x3, x1, x2
        #10 pc_F = 32'h0C; instr_F = 32'hffd00113;                 // addi x2, x0, -3
        #10 pc_F = 32'h10; instr_F = 32'h40208233;                 // sub  x4, x1, x2
        #10 pc_F = 32'h14; instr_F = 32'h00402703;                 // lw   x14, 4(x0)
        #10 pc_F = 32'h18; instr_F = 32'h00302223;                 // sw   x3, 4(x0)
        #10 pc_F = 32'h1C; instr_F = 32'h00370463;                 // beq  x14, x3, +8
        #10 pc_F = 32'h20; instr_F = 32'h0080086f;                 // jal  x16, +8
        #10 valid_F = 0; pc_F = 32'h24; instr_F = 32'h002081b3;    // ô trống mang lệnh add
        #40 $finish;
    end
endmodule
