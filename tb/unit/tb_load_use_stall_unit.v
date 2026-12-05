`timescale 1ns/1ps
// Kiểm thử load_use_stall_unit (load-use hazard, kĩ thuật Stall).
// Phần 1: từng trường hợp có hoặc không có load-use hazard.
// Phần 2: nối module với pipe_if_id, pipe_id_ex để xem stall làm gì qua từng cạnh lên clk:
//         lệnh ở ID đứng yên 1 chu kỳ, EX nhận một ô trống.
module tb_load_use_stall_unit;
    integer passed = 0;
    integer failed = 0;

    task check;
        input [31:0]   actual;
        input [31:0]   expected;
        input [8*56:1] name;
        begin
            if (actual === expected) begin
                $display("[PASS] %0s", name);
                passed = passed + 1;
            end else begin
                $display("[FAIL] %0s: ra %h, mong doi %h", name, actual, expected);
                failed = failed + 1;
            end
        end
    endtask

    // =============================== PHẦN 1 ===============================
    reg        valid_E, mem_read_E, valid_D;
    reg  [4:0] rd_E, rs1_D, rs2_D;
    wire       lw_stall, stall_F, stall_D, flush_E;

    load_use_stall_unit dut (
        .valid_E(valid_E), .mem_read_E(mem_read_E), .rd_E(rd_E),
        .valid_D(valid_D), .rs1_D(rs1_D), .rs2_D(rs2_D),
        .lw_stall(lw_stall), .stall_F(stall_F), .stall_D(stall_D), .flush_E(flush_E)
    );

    // Kiểm cả 4 đầu ra cùng lúc: cả 4 phải bằng nhau và bằng expected.
    task check_stall;
        input          expected;
        input [8*56:1] name;
        begin
            #1;
            check({lw_stall, stall_F, stall_D, flush_E}, {4{expected}}, name);
        end
    endtask

    // =============================== PHẦN 2 ===============================
    // Mã lệnh dùng trong phần 2:
    localparam [31:0] LW_X5  = 32'h0000A283;   // lw  x5, 0(x1)
    localparam [31:0] ADD_X6 = 32'h00728333;   // add x6, x5, x7   (cần x5 ngay)
    localparam [31:0] SUB_X8 = 32'h40208433;   // sub x8, x1, x2   (lệnh tiếp theo)

    reg         clk = 0;
    reg         rst = 1;
    always #5 clk = ~clk;

    // Đầu vào IF/ID: lệnh đang lấy ở IF.
    reg  [31:0] pc_F2, instr_F2;
    // Đầu vào ID/EX: lệnh ở ID sau khi giải mã (testbench tự đặt).
    reg         id_valid, id_mem_read, id_reg_write;
    reg  [31:0] id_pc;
    reg  [4:0]  id_rs1, id_rs2, id_rd;

    wire        valid_D2;
    wire [31:0] pc_D2, instr_D2;
    wire        valid_E2, mem_read_E2, reg_write_E2;
    wire [31:0] pc_E2;
    wire [4:0]  rd_E2, rs1_E2, rs2_E2;
    wire        lw_stall2, stall_F2, stall_D2, flush_E2;

    load_use_stall_unit u_stall (
        .valid_E(valid_E2), .mem_read_E(mem_read_E2), .rd_E(rd_E2),
        .valid_D(valid_D2), .rs1_D(instr_D2[19:15]), .rs2_D(instr_D2[24:20]),
        .lw_stall(lw_stall2), .stall_F(stall_F2), .stall_D(stall_D2), .flush_E(flush_E2)
    );

    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .stall_D(stall_D2), .flush_D(1'b0),
        .valid_F(1'b1), .pc_F(pc_F2), .instr_F(instr_F2),
        .valid_D(valid_D2), .pc_D(pc_D2), .instr_D(instr_D2)
    );

    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(flush_E2),
        .valid_D(id_valid), .pc_D(id_pc), .rs1_value_D(32'd0), .rs2_value_D(32'd0),
        .imm_D(32'd0), .rs1_D(id_rs1), .rs2_D(id_rs2), .rd_D(id_rd),
        .alu_src_D(1'b0), .branch_D(1'b0), .jump_D(1'b0),
        .mem_read_D(id_mem_read), .mem_write_D(1'b0), .reg_write_D(id_reg_write),
        .alu_ctrl_D(4'd0), .result_src_D(2'd0),
        .valid_E(valid_E2), .pc_E(pc_E2), .rs1_value_E(), .rs2_value_E(), .imm_E(),
        .rs1_E(rs1_E2), .rs2_E(rs2_E2), .rd_E(rd_E2),
        .alu_src_E(), .branch_E(), .jump_E(),
        .mem_read_E(mem_read_E2), .mem_write_E(), .reg_write_E(reg_write_E2),
        .alu_ctrl_E(), .result_src_E()
    );

    initial begin
        $display("==================================================");
        $display("   KIEM THU LOAD_USE_STALL_UNIT (LOAD-USE HAZARD)");
        $display("==================================================");

        // ---------------- Phần 1 ----------------
        // Gốc: LW ở EX ghi x5; lệnh ở ID đọc x1, x2.
        valid_E = 1; mem_read_E = 1; rd_E = 5'd5; valid_D = 1; rs1_D = 5'd1; rs2_D = 5'd2;

        // 1. Lệnh ở ID đọc x5 làm rs1: phải stall.
        rs1_D = 5'd5; check_stall(1'b1, "1. LW ghi x5, ID doc x5 (rs1): stall");

        // 2. Lệnh ở ID đọc x5 làm rs2: phải stall.
        rs1_D = 5'd1; rs2_D = 5'd5; check_stall(1'b1, "2. LW ghi x5, ID doc x5 (rs2): stall");

        // 3. Lệnh ở ID không đọc x5: không stall.
        rs1_D = 5'd1; rs2_D = 5'd2; check_stall(1'b0, "3. ID khong doc x5: khong stall");

        // 4. Lệnh ở EX không phải LW (ví dụ ADD ghi x5): không stall, forwarding xử lý.
        rs1_D = 5'd5; mem_read_E = 0; check_stall(1'b0, "4. EX la ADD, khong phai LW: khong stall");

        // 5. LW ghi vào x0: không stall, x0 luôn bằng 0.
        mem_read_E = 1; rd_E = 5'd0; rs1_D = 5'd0; check_stall(1'b0, "5. LW ghi x0: khong stall");

        // 6. Ô trống ở EX (valid_E = 0): không stall.
        rd_E = 5'd5; rs1_D = 5'd5; valid_E = 0; check_stall(1'b0, "6. O trong o EX: khong stall");

        // 7. Ô trống ở ID (valid_D = 0): không stall.
        valid_E = 1; valid_D = 0; check_stall(1'b0, "7. O trong o ID: khong stall");

        // ---------------- Phần 2 ----------------
        // Reset 1 chu kỳ: IF/ID, ID/EX về ô trống.
        pc_F2 = 32'h0; instr_F2 = 32'h0;
        id_valid = 0; id_pc = 0; id_rs1 = 0; id_rs2 = 0; id_rd = 0; id_mem_read = 0; id_reg_write = 0;
        @(posedge clk); #1;
        rst = 0;

        // Cạnh lên thứ 1: LW vào EX, ADD (cần x5) vào ID.
        @(negedge clk);
        id_valid = 1; id_pc = 32'h0; id_rs1 = 5'd1; id_rs2 = 5'd0; id_rd = 5'd5;
        id_mem_read = 1; id_reg_write = 1;                         // ID/EX nhận LW
        pc_F2 = 32'h4; instr_F2 = ADD_X6;                          // IF/ID nhận ADD
        @(posedge clk); #1;
        check(valid_E2 && mem_read_E2 && rd_E2 == 5'd5, 1, "P2. Sau canh 1: LW o EX");
        check(instr_D2, ADD_X6, "P2. Sau canh 1: ADD o ID");
        check(lw_stall2, 1'b1, "P2. LW o EX, ADD o ID doc x5: lw_stall = 1");

        // Cạnh lên thứ 2: đang stall.
        //   IF muốn đưa SUB vào ID, ID muốn đưa ADD vào EX, nhưng:
        //   - stall_D giữ IF/ID: ADD vẫn ở ID, SUB chưa vào.
        //   - flush_E xóa ID/EX: EX nhận ô trống thay cho ADD.
        @(negedge clk);
        id_valid = 1; id_pc = 32'h4; id_rs1 = 5'd5; id_rs2 = 5'd7; id_rd = 5'd6;
        id_mem_read = 0; id_reg_write = 1;                         // ID muốn đưa ADD đi
        pc_F2 = 32'h8; instr_F2 = SUB_X8;                          // IF muốn đưa SUB vào
        @(posedge clk); #1;
        check(instr_D2, ADD_X6, "P2. Sau canh 2: ADD van o ID (giu IF/ID)");
        check(pc_D2, 32'h4, "P2. Sau canh 2: PC o ID van la 0x4");
        check(valid_E2, 1'b0, "P2. Sau canh 2: EX la o trong (xoa ID/EX)");
        check(reg_write_E2, 1'b0, "P2. Sau canh 2: o trong khong ghi thanh ghi");
        check(lw_stall2, 1'b0, "P2. Sau canh 2: het stall (EX la o trong)");

        // Cạnh lên thứ 3: hết stall, chạy tiếp bình thường.
        //   ADD vào EX (lúc này LW đã ở MEM, chu kỳ sau ở WB để chuyển tiếp), SUB vào ID.
        @(posedge clk); #1;
        check(valid_E2 && rd_E2 == 5'd6 && rs1_E2 == 5'd5, 1, "P2. Sau canh 3: ADD vao EX");
        check(instr_D2, SUB_X8, "P2. Sau canh 3: SUB vao ID");

        $display("==================================================");
        $display("   TONG KET LOAD_USE_STALL_UNIT_TB: %0d PASSED, %0d FAILED", passed, failed);
        $display("==================================================");
        if (failed != 0) $fatal(1, "Load-use checks failed");
        $finish;
    end
endmodule
