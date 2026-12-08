`timescale 1ns/1ps

// Nối IF -> ID -> EX với vòng nhảy EX -> PC (chưa có MEM, WB). Không nối control_flush_unit.
// Mục tiêu: luồng điều khiển: lệnh nhảy ở EX đổi được PC, và có đúng 2 lệnh lấy nhầm tới EX (lý do cần flush).
// Đầu vào: 5 lệnh nạp thẳng vào Instruction Memory; BEQ so x0 với x0 nên luôn rẽ, không cần nạp sẵn thanh ghi.
//   0x00 addi x1, x0, 1        lệnh thường
//   0x04 beq  x0, x0, +12      rẽ tới 0x10
//   0x08 addi x2, x0, 2        lấy nhầm 1
//   0x0C addi x3, x0, 3        lấy nhầm 2
//   0x10 jal  x0, -16          nhảy về 0x00
// Sóng: simulation/vcd/tb_front_end_link.vcd.
// PASS khi sau mỗi cạnh lên, pc_F, pc_E, redirect_E (và target_E khi nhảy) đúng như bảng:
//   sau cạnh   pc_F   pc_E   redirect_E  target_E
//   25 ns      0x08   0x00   0                     addi ở EX
//   35 ns      0x0C   0x04   1           0x10      <- beq ở EX quyết định rẽ
//   45 ns      0x10   0x08   0                     <- PC đã nhảy, nhưng lấy nhầm 1 vẫn tới EX
//   55 ns      0x14   0x0C   0                     <- lấy nhầm 2 vẫn tới EX
//   65 ns      0x18   0x10   1           0x00      <- jal ở EX nhảy về 0x00
//   75 ns      0x00   0x14   0                     <- PC về 0x00, lệnh lấy nhầm (NOP) vẫn tới EX
module tb_front_end_link;
    //==================== Tín hiệu ====================
    reg         clk = 0, rst = 1;
    wire [31:0] pc_F, instr_F, pc_next, pc_D, instr_D;
    // dec_*: đầu ra Control Unit, chưa chặn theo valid_D.
    wire        valid_D, dec_alu_src, dec_branch, dec_jump, dec_mem_read, dec_mem_write, dec_reg_write;
    wire [3:0]  dec_alu_ctrl;
    wire [1:0]  dec_result_src;
    wire [31:0] rs1_value_D, rs2_value_D, imm_D;
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, redirect_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;

    //==================== IF ====================
    // Vòng EX -> IF.
    assign pc_next = (valid_E && redirect_E) ? target_E : pc_F + 32'd4;

    pc u_pc (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));

    instruction_memory u_imem (.addr(pc_F), .instr(instr_F));

    // Không flush: 2 lệnh lấy nhầm vẫn đi tiếp.
    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0),
        .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    //==================== ID ====================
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
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    always #5 clk = ~clk;

    //==================== Đối chiếu PC và địa chỉ đích ====================
    integer errors = 0;
    // Chờ cạnh lên kế tiếp, đọc sau 1 ns rồi so với một dòng của bảng ở đầu file.
    // Chỉ so target_E khi có nhảy (không nhảy thì target_E không được dùng).
    task step(input [31:0] exp_pc_F, input [31:0] exp_pc_E, input exp_redirect, input [31:0] exp_target);
        begin
            @(posedge clk); #1;
            if (pc_F === exp_pc_F && pc_E === exp_pc_E && redirect_E === exp_redirect &&
                (!exp_redirect || target_E === exp_target)) begin
                $display("  %0d ns: pc_F=0x%h pc_E=0x%h redirect_E=%b OK", $time - 1,
                         pc_F[7:0], pc_E[7:0], redirect_E);
                if (redirect_E) $display("         nhảy tới target_E=0x%h OK", target_E[7:0]);
            end else begin
                $display("FAIL: %0d ns: pc_F=%h pc_E=%h redirect_E=%b target_E=%h, mong đợi %h %h %b %h",
                         $time - 1, pc_F, pc_E, redirect_E, target_E,
                         exp_pc_F, exp_pc_E, exp_redirect, exp_target);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        @(negedge rst); @(posedge clk);          // cạnh 15 ns: lệnh đầu vào IF/ID
        //    pc_F    pc_E    redirect_E  target_E
        step(32'h08, 32'h00, 0, 0);              // 25 ns
        step(32'h0C, 32'h04, 1, 32'h10);         // 35 ns  beq rẽ tới 0x10
        step(32'h10, 32'h08, 0, 0);              // 45 ns  lấy nhầm 1 tới EX
        step(32'h14, 32'h0C, 0, 0);              // 55 ns  lấy nhầm 2 tới EX
        step(32'h18, 32'h10, 1, 32'h00);         // 65 ns  jal về 0x00
        step(32'h00, 32'h14, 0, 0);              // 75 ns  PC đã về 0x00
        if (errors == 0) $display("RESULT: PASS tb_front_end_link 6 chu kỳ, PC và địa chỉ đích đúng");
        else             $display("RESULT: FAIL tb_front_end_link %0d lỗi", errors);
    end

    //==================== Kịch bản ====================
    initial begin
        $dumpfile("simulation/vcd/tb_front_end_link.vcd");
        $dumpvars(0, tb_front_end_link);
        // Nạp chương trình sau khi Instruction Memory khởi tạo NOP.
        #1;
        u_imem.memory[0] = 32'h00100093;   // addi x1, x0, 1
        u_imem.memory[1] = 32'h00000663;   // beq  x0, x0, +12
        u_imem.memory[2] = 32'h00200113;   // addi x2, x0, 2   (lấy nhầm 1)
        u_imem.memory[3] = 32'h00300193;   // addi x3, x0, 3   (lấy nhầm 2)
        u_imem.memory[4] = 32'hff1ff06f;   // jal  x0, -16
        #9 rst = 0;                        // nhả reset ở 10 ns
        #80 $finish;
    end
endmodule
