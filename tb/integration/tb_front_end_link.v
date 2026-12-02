`timescale 1ns/1ps

// Kiểm thử tích hợp GIỮA CÁC KHỐI: IF -> ID -> EX, có vòng phản hồi rẽ nhánh EX -> IF.
// Nối giống hệt cpu_pipeline.v (PC, IMEM, IF/ID, Control, Register File, Imm, ID/EX, EX).
// Testbench chỉ nạp chương trình và nạp sẵn x1, x2, x3 (khối WB chưa nối ở đây).
// Kiểm tra từng chu kỳ:
// - pc_F theo đúng dòng lấy lệnh, kể cả khi BEQ rẽ và JAL nhảy lùi.
// - Lệnh ở EX (pc_E) đúng thứ tự, kết quả ALU / redirect / target đúng với mã lệnh.
// - Sau lệnh rẽ, đúng 2 lệnh sai đường vẫn tới EX (CPU chưa có flush).
//
// Chương trình (x1 = 100, x2 = 200, x3 = 200):
//   0x00 addi x5, x1, 7      -> 107
//   0x04 add  x6, x1, x2     -> 300
//   0x08 beq  x2, x3, +16    -> rẽ tới 0x18
//   0x0C addi x7, x0, 1      (sai đường, vẫn tới EX)
//   0x10 addi x8, x0, 2      (sai đường, vẫn tới EX)
//   0x14 addi x9, x0, 3      (không được lấy)
//   0x18 beq  x1, x2, +8     -> không rẽ
//   0x1C jal  x10, -28       -> nhảy về 0x00, pc + 4 = 0x20
//   0x20 addi x11, x0, 32    (sai đường)
//   0x24 addi x12, x0, 36    (sai đường)
module tb_front_end_link;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_front_end_link.vcd");
        $dumpvars(0, tb_front_end_link);
    end
`endif

    reg clk, rst;

    // ---------------- IF ----------------
    wire [31:0] pc_F, instr_F, pc_next, target_E;
    wire        redirect_E, valid_E;
    assign pc_next = (valid_E && redirect_E) ? target_E : pc_F + 32'd4;
    pc u_pc (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem (.addr(pc_F), .instr(instr_F));

    wire        valid_D;
    wire [31:0] pc_D, instr_D;
    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    // ---------------- ID ----------------
    wire decoded_alu_src, decoded_branch, decoded_jump;
    wire decoded_mem_read, decoded_mem_write, decoded_reg_write;
    wire [3:0] decoded_alu_ctrl;
    wire [1:0] decoded_result_src;
    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(decoded_alu_src), .alu_ctrl(decoded_alu_ctrl),
        .branch(decoded_branch), .jump(decoded_jump),
        .mem_read(decoded_mem_read), .mem_write(decoded_mem_write),
        .reg_write(decoded_reg_write), .result_src(decoded_result_src)
    );
    wire [31:0] rs1_value_D, rs2_value_D, imm_D;
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(instr_D[19:15]), .rs2(instr_D[24:20]), .rd(5'd0),
        .write_data(32'd0), .reg_write(1'b0),
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );
    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));

    wire        alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(instr_D[11:7]),
        .alu_src_D(valid_D && decoded_alu_src), .branch_D(valid_D && decoded_branch),
        .jump_D(valid_D && decoded_jump), .mem_read_D(valid_D && decoded_mem_read),
        .mem_write_D(valid_D && decoded_mem_write), .reg_write_D(valid_D && decoded_reg_write),
        .alu_ctrl_D(valid_D ? decoded_alu_ctrl : 4'd0),
        .result_src_D(valid_D ? decoded_result_src : 2'd0),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    // ---------------- EX ----------------
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E;
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer k;

    // Dòng lấy lệnh mong đợi: lặp lại chu kỳ 9 lệnh.
    reg [31:0] fetch_seq [0:8];

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h", $time, name, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_front_end_link (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_front_end_link (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Kết quả EX mong đợi theo PC của lệnh đang ở EX.
    task check_ex(input [31:0] pc);
        begin
            case (pc)
                32'h00: begin check("0x00 addi x5 = 107", alu_result_E, 32'd107);
                              check("0x00 khong re", redirect_E, 1'b0); end
                32'h04: begin check("0x04 add x6 = 300", alu_result_E, 32'd300);
                              check("0x04 khong re", redirect_E, 1'b0); end
                32'h08: begin check("0x08 beq re", redirect_E, 1'b1);
                              check("0x08 beq target 0x18", target_E, 32'h18); end
                32'h0C: begin check("0x0C sai duong van toi EX", alu_result_E, 32'd1);
                              check("0x0C khong re", redirect_E, 1'b0); end
                32'h10: begin check("0x10 sai duong van toi EX", alu_result_E, 32'd2);
                              check("0x10 khong re", redirect_E, 1'b0); end
                32'h18: begin check("0x18 beq khong re", redirect_E, 1'b0);
                              check("0x18 beq ALU = 100-200", alu_result_E, 32'hFFFFFF9C); end
                32'h1C: begin check("0x1C jal re", redirect_E, 1'b1);
                              check("0x1C jal target 0x00", target_E, 32'h00);
                              check("0x1C jal pc+4", pc_plus4_E, 32'h20);
                              check("0x1C jal rd = x10", rd_E, 5'd10); end
                32'h20: begin check("0x20 sai duong", alu_result_E, 32'd32);
                              check("0x20 khong re", redirect_E, 1'b0); end
                32'h24: begin check("0x24 sai duong", alu_result_E, 32'd36);
                              check("0x24 khong re", redirect_E, 1'b0); end
                default: check("PC o EX khong mong doi", pc, 32'hFFFFFFFF);
            endcase
        end
    endtask

    initial begin
        clk = 0; rst = 1;
        #1;
        u_imem.memory[0] = 32'h00708293;  // addi x5, x1, 7
        u_imem.memory[1] = 32'h00208333;  // add  x6, x1, x2
        u_imem.memory[2] = 32'h00310863;  // beq  x2, x3, 16
        u_imem.memory[3] = 32'h00100393;  // addi x7, x0, 1
        u_imem.memory[4] = 32'h00200413;  // addi x8, x0, 2
        u_imem.memory[5] = 32'h00300493;  // addi x9, x0, 3
        u_imem.memory[6] = 32'h00208463;  // beq  x1, x2, 8
        u_imem.memory[7] = 32'hfe5ff56f;  // jal  x10, -28
        u_imem.memory[8] = 32'h02000593;  // addi x11, x0, 32
        u_imem.memory[9] = 32'h02400613;  // addi x12, x0, 36
        fetch_seq[0] = 32'h00; fetch_seq[1] = 32'h04; fetch_seq[2] = 32'h08;
        fetch_seq[3] = 32'h0C; fetch_seq[4] = 32'h10; fetch_seq[5] = 32'h18;
        fetch_seq[6] = 32'h1C; fetch_seq[7] = 32'h20; fetch_seq[8] = 32'h24;

        // Reset 2 chu kỳ, kiểm tra trạng thái rỗng.
        @(posedge clk); @(posedge clk); #1;
        check("reset pc_F = 0", pc_F, 32'd0);
        check("reset valid_E = 0", valid_E, 1'b0);
        check("reset khong re", redirect_E, 1'b0);

        // Nhả reset và nạp sẵn Register File (Register File bị xóa khi reset,
        // nên nạp trực tiếp ngay lúc nhả để PC bắt đầu đúng từ 0).
        @(negedge clk);
        rst = 0;
        u_rf.registers[1] = 32'd100;
        u_rf.registers[2] = 32'd200;
        u_rf.registers[3] = 32'd200;

        // 3 vòng của chương trình (27 chu kỳ): sau cạnh lên thứ k,
        // pc_F = dòng lấy lệnh [k], lệnh ở EX = dòng lấy lệnh [k - 2].
        for (k = 1; k <= 27; k = k + 1) begin
            @(posedge clk); #1;
            check("pc_F theo dong lay lenh", pc_F, fetch_seq[k % 9]);
            if (k < 2)
                check("EX chua co lenh", valid_E, 1'b0);
            else begin
                check("EX co lenh hop le", valid_E, 1'b1);
                check("thu tu lenh o EX", pc_E, fetch_seq[(k - 2) % 9]);
                check_ex(pc_E);
            end
            check("lenh 0x14 khong bao gio duoc lay", pc_F == 32'h14, 1'b0);
        end

        report;
    end

endmodule
