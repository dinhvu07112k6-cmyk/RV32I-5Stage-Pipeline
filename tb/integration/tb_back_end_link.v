`timescale 1ns/1ps

// Nối ID/EX -> EX -> MEM -> WB với vòng ghi về WB -> Register File -> ID. Testbench giả làm bộ giải mã.
// Mục tiêu: luồng dữ liệu: 3 nguồn ghi về (ALU, RAM, PC + 4) đi đúng tới Register File, và kết quả ghi về
//   đọc lại được ở ID. Không có forwarding nên lệnh đọc phải cách lệnh ghi 3 NOP (lý do cần forwarding).
// Đầu vào: addi x1, x0, 5; 3 NOP; addi x2, x1, 1; sw x1, 8(x0); lw x3, 8(x0); jal x4; 4 NOP.
// Sóng: simulation/vcd/tb_back_end_link.vcd
//   khoảng (ns)  sự kiện                                          kết quả
//   45-55        addi x1 ở WB: rd_W = 1, write_data_W = 5         x1 = 5 ở cạnh 55 ns
//   60-70        addi x2 ở ID đọc x1: rs1_value_D = 5             (đã cách 3 NOP nên đọc được giá trị mới)
//   85-95        addi x2 ở WB: rd_W = 2, write_data_W = 6         x2 = 6 ở cạnh 95 ns
//   85-95        sw ở MEM: mem_write_M = 1                        memory[2] (địa chỉ 8) = 5 ở cạnh 95 ns
//   105-115      lw ở WB: rd_W = 3, write_data_W = 5              x3 = 5 ở cạnh 115 ns
//   115-125      jal ở WB: rd_W = 4, write_data_W = 0x20          x4 = 0x20 ở cạnh 125 ns
// PASS khi cuối cùng: x1 = 5, x2 = 6, memory[2] (địa chỉ 8) = 5, x3 = 5, x4 = 0x20.
module tb_back_end_link;
    //==================== Tín hiệu ====================
    reg         clk = 0, rst = 1;
    reg         valid_D = 0, alu_src_D = 0, jump_D = 0, mem_read_D = 0, mem_write_D = 0, reg_write_D = 0;
    reg  [31:0] pc_D = 32'hFFFFFFFC, imm_D = 0;         // id() tăng 4 trước: lệnh đầu ở 0x00
    reg  [4:0]  rs1_D = 0, rs2_D = 0, rd_D = 0;
    reg  [1:0]  result_src_D = 0;
    wire [31:0] rs1_value_D, rs2_value_D;
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, redirect_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire [4:0]  rd_E, rd_M, rd_W;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E, result_src_M, result_src_W;
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M, valid_W, reg_write_W, wb_write_en;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W, write_data_W;

    //==================== ID: Register File (cổng ghi nối từ WB) ====================
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1_D), .rs2(rs2_D),
        .rd(rd_W), .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );

    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(1'b0), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(rd_D), .rs1_D(rs1_D), .rs2_D(rs2_D),
        .alu_src_D(alu_src_D), .branch_D(1'b0), .jump_D(jump_D),
        .mem_read_D(mem_read_D), .mem_write_D(mem_write_D), .reg_write_D(reg_write_D),
        .alu_ctrl_D(4'd0), .result_src_D(result_src_D),          // mọi lệnh dùng ADD
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    //==================== EX ====================
    // Không có forwarding_unit.
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
    );

    //==================== MEM ====================
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M),
        .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M)
    );

    pipe_mem_wb u_mem_wb (
        .clk(clk), .rst(rst), .valid_M(valid_M),
        .alu_result_M(alu_result_M), .mem_data_M(mem_data_M), .pc_plus4_M(pc_plus4_M),
        .rd_M(rd_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W)
    );

    //==================== WB ====================
    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W),
        .mem_data_W(mem_data_W), .pc_plus4_W(pc_plus4_W),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    always #5 clk = ~clk;

    //==================== Task giả làm bộ giải mã ====================
    // Sau 10 ns đưa một lệnh vào ID. ctrl = {alu_src, jump, mem_read, mem_write, reg_write}, rsrc = result_src.
    task id(input v, input [4:0] rd, rs1, rs2, input [31:0] imm, input [4:0] ctrl, input [1:0] rsrc);
        begin
            #10 {valid_D, rd_D, rs1_D, rs2_D, imm_D, alu_src_D, jump_D, mem_read_D, mem_write_D,
                 reg_write_D, result_src_D} = {v, rd, rs1, rs2, imm, ctrl, rsrc};
            pc_D = pc_D + 4;
        end
    endtask
    // Viết kịch bản như hợp ngữ: sw(rs2, imm, rs1) = sw rs2, imm(rs1).
    task addi(input [4:0] rd, rs1, input [31:0] imm); id(1, rd, rs1, 0, imm, 5'b10001, 0); endtask
    task sw  (input [4:0] rs2, input [31:0] imm, input [4:0] rs1); id(1, 0, rs1, rs2, imm, 5'b10010, 0); endtask
    task lw  (input [4:0] rd, input [31:0] imm, input [4:0] rs1);  id(1, rd, rs1, 0, imm, 5'b10101, 1); endtask
    task jal (input [4:0] rd);                        id(1, rd, 0, 0, 8, 5'b01001, 2); endtask
    task nop;                                         id(0, 0, 0, 0, 0, 5'b00000, 0); endtask

    //==================== Đối chiếu thanh ghi và bộ nhớ ====================
    integer errors = 0;
    // Tên phép kiểm tra viết không dấu: Icarus làm hỏng chữ có dấu khi truyền chuỗi qua task.
    task check(input [31:0] actual, input [31:0] expected, input [8*40-1:0] name);
        begin
            if (actual === expected) $display("  %0s = %0d (mong đợi %0d) OK", name, actual, expected);
            else begin
                $display("FAIL: %0s = %0d, mong đợi %0d", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    //==================== Kịch bản ====================
    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_back_end_link.vcd");
        $dumpvars(0, tb_back_end_link);
        // Mảng phải khai báo từng ô mới hiện trên sóng.
        for (i = 0; i < 4; i = i + 1)  $dumpvars(0, u_dmem.memory[i]);
        for (i = 0; i < 5; i = i + 1)  $dumpvars(0, u_rf.registers[i]);
        #10 rst = 0;
        addi(1, 0, 5);  nop; nop; nop;     // 0x00: x1 = 5 (nguồn ALU); 3 NOP chờ x1 ghi về
        addi(2, 1, 1);                     // 0x10: đọc x1 ở ID: x2 = x1 + 1 = 6
        sw(1, 8, 0);                       // 0x14: memory[2] (địa chỉ 8) = x1 = 5
        lw(3, 8, 0);                       // 0x18: x3 = memory[2] (địa chỉ 8) = 5 (nguồn RAM)
        jal(4);                            // 0x1C: x4 = PC + 4 = 0x20 (nguồn PC + 4)
        nop; nop; nop; nop;                // chờ jal đi hết tới WB
        #10;
        check(u_rf.registers[1], 5,  "x1 (addi, nguon ALU)");
        check(u_rf.registers[2], 6,  "x2 (addi doc lai x1)");
        check(u_dmem.memory[2],  5,  "memory[2] (dia chi 8, sw)");
        check(u_rf.registers[3], 5,  "x3 (lw, nguon RAM)");
        check(u_rf.registers[4], 32, "x4 (jal, PC + 4 = 0x20)");
        if (errors == 0) $display("RESULT: PASS tb_back_end_link thanh ghi và RAM đúng");
        else             $display("RESULT: FAIL tb_back_end_link %0d lỗi", errors);
        $finish;
    end
endmodule
