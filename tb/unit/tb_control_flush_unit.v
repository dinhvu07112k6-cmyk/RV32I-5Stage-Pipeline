`timescale 1ns/1ps
// Kiểm thử control_flush_unit (control hazard, kĩ thuật Flush).
// Phần 1: bảng chân trị của module (redirect_E = 0 và 1).
// Phần 2: nối module với pipe_if_id, pipe_id_ex để xem flush làm gì qua từng cạnh lên clk:
//         2 lệnh lấy nhầm sau lệnh nhảy biến thành ô trống, lệnh ở địa chỉ đích chạy tiếp.
module tb_control_flush_unit;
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
    reg  redirect_E;
    wire flush_D, flush_E;

    control_flush_unit dut (.redirect_E(redirect_E), .flush_D(flush_D), .flush_E(flush_E));

    // =============================== PHẦN 2 ===============================
    // Chương trình ví dụ:
    //   0x00: beq x1, x2, 12    -> nhảy tới 0x0C
    //   0x04: add x3, x1, x2    -> lấy nhầm
    //   0x08: sub x4, x1, x2    -> lấy nhầm
    //   0x0C: or  x5, x1, x2    -> lệnh đúng
    localparam [31:0] ADD_X3 = 32'h002081B3;   // add x3, x1, x2
    localparam [31:0] SUB_X4 = 32'h40208233;   // sub x4, x1, x2
    localparam [31:0] OR_X5  = 32'h0020E2B3;   // or  x5, x1, x2

    reg         clk = 0;
    reg         rst = 1;
    always #5 clk = ~clk;

    reg         redirect_E2;                   // testbench đóng vai BEQ ở EX
    reg  [31:0] pc_F2, instr_F2;               // lệnh đang lấy ở IF
    reg         id_valid, id_reg_write;        // lệnh ở ID sau khi giải mã
    reg  [31:0] id_pc;
    reg  [4:0]  id_rd;

    wire        flush_D2, flush_E2;
    wire        valid_D2;
    wire [31:0] pc_D2, instr_D2;
    wire        valid_E2, reg_write_E2;
    wire [31:0] pc_E2;
    wire [4:0]  rd_E2;

    control_flush_unit u_flush (.redirect_E(redirect_E2), .flush_D(flush_D2), .flush_E(flush_E2));

    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(flush_D2),
        .valid_F(1'b1), .pc_F(pc_F2), .instr_F(instr_F2),
        .valid_D(valid_D2), .pc_D(pc_D2), .instr_D(instr_D2)
    );

    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(flush_E2),
        .valid_D(id_valid), .pc_D(id_pc), .rs1_value_D(32'd0), .rs2_value_D(32'd0),
        .imm_D(32'd0), .rs1_D(5'd1), .rs2_D(5'd2), .rd_D(id_rd),
        .alu_src_D(1'b0), .branch_D(1'b0), .jump_D(1'b0),
        .mem_read_D(1'b0), .mem_write_D(1'b0), .reg_write_D(id_reg_write),
        .alu_ctrl_D(4'd0), .result_src_D(2'd0),
        .valid_E(valid_E2), .pc_E(pc_E2), .rs1_value_E(), .rs2_value_E(), .imm_E(),
        .rs1_E(), .rs2_E(), .rd_E(rd_E2),
        .alu_src_E(), .branch_E(), .jump_E(),
        .mem_read_E(), .mem_write_E(), .reg_write_E(reg_write_E2),
        .alu_ctrl_E(), .result_src_E()
    );

    initial begin
        $display("==================================================");
        $display("   KIEM THU CONTROL_FLUSH_UNIT (CONTROL HAZARD)");
        $display("==================================================");

        // ---------------- Phần 1 ----------------
        // 1. Không nhảy (BEQ không nhảy, hoặc không phải lệnh nhảy): không xóa gì.
        redirect_E = 0; #1;
        check(flush_D, 1'b0, "1. Khong nhay: flush_D = 0");
        check(flush_E, 1'b0, "1. Khong nhay: flush_E = 0");

        // 2. Có nhảy (JAL, hoặc BEQ có rs1 = rs2): xóa cả IF/ID và ID/EX.
        redirect_E = 1; #1;
        check(flush_D, 1'b1, "2. Co nhay: flush_D = 1");
        check(flush_E, 1'b1, "2. Co nhay: flush_E = 1");

        // ---------------- Phần 2 ----------------
        // Reset 1 chu kỳ.
        redirect_E2 = 0; pc_F2 = 32'h0; instr_F2 = 32'h0;
        id_valid = 0; id_pc = 0; id_rd = 0; id_reg_write = 0;
        @(posedge clk); #1;
        rst = 0;

        // Cạnh lên thứ 1: BEQ đã vào EX (testbench chưa bật redirect), ADD lấy nhầm vào ID.
        @(negedge clk);
        pc_F2 = 32'h4; instr_F2 = ADD_X3;
        @(posedge clk); #1;
        check(instr_D2, ADD_X3, "P2. Sau canh 1: ADD (lay nham) o ID");

        // Trong chu kỳ này BEQ ở EX quyết định nhảy: redirect_E = 1.
        //   IF đang lấy SUB (lấy nhầm), ID muốn đưa ADD (lấy nhầm) vào EX.
        @(negedge clk);
        redirect_E2 = 1;
        pc_F2 = 32'h8; instr_F2 = SUB_X4;                     // IF muốn đưa SUB vào ID
        id_valid = 1; id_pc = 32'h4; id_rd = 5'd3; id_reg_write = 1;   // ID muốn đưa ADD vào EX
        #1;
        check(flush_D2, 1'b1, "P2. BEQ nhay: flush_D = 1");
        check(flush_E2, 1'b1, "P2. BEQ nhay: flush_E = 1");

        // Cạnh lên thứ 2: flush. Cả 2 lệnh lấy nhầm thành ô trống. PC nhận 0x0C (ở cpu_pipeline).
        @(posedge clk); #1;
        check(valid_D2, 1'b0, "P2. Sau canh 2: ID la o trong (SUB bi xoa)");
        check(instr_D2, 32'h0, "P2. Sau canh 2: ma lenh o ID = 0");
        check(valid_E2, 1'b0, "P2. Sau canh 2: EX la o trong (ADD bi xoa)");
        check(reg_write_E2, 1'b0, "P2. Sau canh 2: ADD khong con ghi x3");

        // Cạnh lên thứ 3: hết nhảy, IF lấy lệnh đúng ở 0x0C.
        @(negedge clk);
        redirect_E2 = 0;
        pc_F2 = 32'hC; instr_F2 = OR_X5;                      // lệnh đúng
        id_valid = 0; id_pc = 0; id_rd = 0; id_reg_write = 0; // ID đang là ô trống
        @(posedge clk); #1;
        check(valid_D2, 1'b1, "P2. Sau canh 3: OR (lenh dung) vao ID");
        check(pc_D2, 32'hC, "P2. Sau canh 3: PC o ID = 0x0C");
        check(instr_D2, OR_X5, "P2. Sau canh 3: ma lenh o ID = OR");
        check(valid_E2, 1'b0, "P2. Sau canh 3: EX van la o trong");

        $display("==================================================");
        $display("   TONG KET CONTROL_FLUSH_UNIT_TB: %0d PASSED, %0d FAILED", passed, failed);
        $display("==================================================");
        if (failed != 0) $fatal(1, "Control flush checks failed");
        $finish;
    end
endmodule
