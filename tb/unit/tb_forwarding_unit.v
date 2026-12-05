`timescale 1ns/1ps
// Kiểm thử forwarding_unit (data hazard, kĩ thuật Forwarding).
// Mỗi nguồn mang một giá trị dễ nhận ra, để nhìn kết quả là biết lấy từ đâu:
//   giá trị đọc ở ID (qua ID/EX): rs1 = 1111_1111, rs2 = 2222_2222
//   kết quả ở MEM:                AAAA_AAAA (PC + 4 của JAL: 0000_0040)
//   giá trị ghi ở WB:             BBBB_BBBB
//   giá trị Register File ở ID:   rs1 = 3333_3333, rs2 = 4444_4444
module tb_forwarding_unit;
    // ---- Đầu vào ----
    reg  [4:0]  rs1_E, rs2_E;
    reg  [31:0] rs1_value_E, rs2_value_E;
    reg         valid_M, reg_write_M;
    reg  [4:0]  rd_M;
    reg  [1:0]  result_src_M;
    reg  [31:0] alu_result_M, pc_plus4_M;
    reg         wb_write_en;
    reg  [4:0]  rd_W;
    reg  [31:0] write_data_W;
    reg  [4:0]  rs1_D, rs2_D;
    reg  [31:0] rf_rs1_value_D, rf_rs2_value_D;

    // ---- Đầu ra ----
    wire [1:0]  forward_a_E, forward_b_E;
    wire [31:0] rs1_fwd_E, rs2_fwd_E;
    wire [31:0] rs1_value_D, rs2_value_D;

    integer passed = 0;
    integer failed = 0;

    forwarding_unit dut (
        .rs1_E(rs1_E), .rs2_E(rs2_E),
        .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .valid_M(valid_M), .reg_write_M(reg_write_M), .rd_M(rd_M),
        .result_src_M(result_src_M), .alu_result_M(alu_result_M), .pc_plus4_M(pc_plus4_M),
        .wb_write_en(wb_write_en), .rd_W(rd_W), .write_data_W(write_data_W),
        .rs1_D(rs1_D), .rs2_D(rs2_D),
        .rf_rs1_value_D(rf_rs1_value_D), .rf_rs2_value_D(rf_rs2_value_D),
        .forward_a_E(forward_a_E), .forward_b_E(forward_b_E),
        .rs1_fwd_E(rs1_fwd_E), .rs2_fwd_E(rs2_fwd_E),
        .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D)
    );

    // So một giá trị với giá trị mong đợi, in PASS hoặc FAIL.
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

    // Trạng thái gốc: không có hazard nào.
    //   Lệnh ở EX đọc x1, x2. Lệnh ở MEM ghi x10. Lệnh ở WB ghi x20. Lệnh ở ID đọc x3, x4.
    task set_no_hazard;
        begin
            rs1_E = 5'd1;           rs2_E = 5'd2;
            rs1_value_E = 32'h1111_1111;  rs2_value_E = 32'h2222_2222;
            valid_M = 1'b1;         reg_write_M = 1'b1;  rd_M = 5'd10;
            result_src_M = 2'b00;   alu_result_M = 32'hAAAA_AAAA;  pc_plus4_M = 32'h0000_0040;
            wb_write_en = 1'b1;     rd_W = 5'd20;        write_data_W = 32'hBBBB_BBBB;
            rs1_D = 5'd3;           rs2_D = 5'd4;
            rf_rs1_value_D = 32'h3333_3333;  rf_rs2_value_D = 32'h4444_4444;
        end
    endtask

    initial begin
        $display("==================================================");
        $display("   KIEM THU FORWARDING_UNIT (DATA HAZARD)");
        $display("==================================================");

        // ---------------- Phần A: chuyển tiếp vào EX ----------------

        // 1. Không có hazard: dùng giá trị đọc ở ID.
        set_no_hazard; #1;
        check(forward_a_E, 2'b00, "1. Khong hazard: forward_a = 00");
        check(forward_b_E, 2'b00, "1. Khong hazard: forward_b = 00");
        check(rs1_fwd_E, 32'h1111_1111, "1. Khong hazard: rs1 lay tu ID/EX");
        check(rs2_fwd_E, 32'h2222_2222, "1. Khong hazard: rs2 lay tu ID/EX");

        // 2. Lệnh ở MEM ghi x1, lệnh ở EX đọc x1 làm rs1: lấy từ MEM.
        set_no_hazard; rd_M = 5'd1; #1;
        check(forward_a_E, 2'b10, "2. MEM ghi rs1: forward_a = 10");
        check(rs1_fwd_E, 32'hAAAA_AAAA, "2. MEM ghi rs1: rs1 = ket qua o MEM");
        check(forward_b_E, 2'b00, "2. MEM ghi rs1: rs2 khong doi");

        // 3. Lệnh ở MEM ghi x2, lệnh ở EX đọc x2 làm rs2: lấy từ MEM.
        set_no_hazard; rd_M = 5'd2; #1;
        check(forward_b_E, 2'b10, "3. MEM ghi rs2: forward_b = 10");
        check(rs2_fwd_E, 32'hAAAA_AAAA, "3. MEM ghi rs2: rs2 = ket qua o MEM");

        // 4. Lệnh ở WB ghi x1: lấy từ WB.
        set_no_hazard; rd_W = 5'd1; #1;
        check(forward_a_E, 2'b01, "4. WB ghi rs1: forward_a = 01");
        check(rs1_fwd_E, 32'hBBBB_BBBB, "4. WB ghi rs1: rs1 = write_data_W");

        // 5. Lệnh ở WB ghi x2: lấy từ WB.
        set_no_hazard; rd_W = 5'd2; #1;
        check(forward_b_E, 2'b01, "5. WB ghi rs2: forward_b = 01");
        check(rs2_fwd_E, 32'hBBBB_BBBB, "5. WB ghi rs2: rs2 = write_data_W");

        // 6. Cả MEM và WB cùng ghi x1: lấy MEM, vì lệnh ở MEM mới hơn.
        set_no_hazard; rd_M = 5'd1; rd_W = 5'd1; #1;
        check(forward_a_E, 2'b10, "6. MEM va WB cung ghi rs1: uu tien MEM");
        check(rs1_fwd_E, 32'hAAAA_AAAA, "6. MEM va WB cung ghi rs1: rs1 = MEM");

        // 7. rs1 và rs2 cùng là x5, lệnh ở MEM ghi x5: cả hai lấy từ MEM.
        set_no_hazard; rs1_E = 5'd5; rs2_E = 5'd5; rd_M = 5'd5; #1;
        check(forward_a_E, 2'b10, "7. rs1 = rs2 = rd_M: forward_a = 10");
        check(forward_b_E, 2'b10, "7. rs1 = rs2 = rd_M: forward_b = 10");

        // 8. Thanh ghi x0: không bao giờ chuyển tiếp, x0 luôn bằng 0.
        set_no_hazard; rs1_E = 5'd0; rd_M = 5'd0; #1;
        check(forward_a_E, 2'b00, "8. rd_M = x0: khong chuyen tiep");

        // 9. Lệnh ở MEM không ghi thanh ghi (SW, BEQ): không chuyển tiếp.
        set_no_hazard; rd_M = 5'd1; reg_write_M = 1'b0; #1;
        check(forward_a_E, 2'b00, "9. MEM khong ghi thanh ghi: 00");

        // 10. Ô trống ở MEM (valid_M = 0): không chuyển tiếp.
        set_no_hazard; rd_M = 5'd1; valid_M = 1'b0; #1;
        check(forward_a_E, 2'b00, "10. O trong o MEM: 00");

        // 11. LW ở MEM: dữ liệu chưa có, không lấy từ MEM (stall_unit đã chặn trước).
        set_no_hazard; rd_M = 5'd1; result_src_M = 2'b01; #1;
        check(forward_a_E, 2'b00, "11. LW o MEM: khong lay tu MEM");

        // 12. LW ở MEM, nhưng WB cũng ghi x1: lấy từ WB.
        set_no_hazard; rd_M = 5'd1; result_src_M = 2'b01; rd_W = 5'd1; #1;
        check(forward_a_E, 2'b01, "12. LW o MEM, WB ghi rs1: lay WB");
        check(rs1_fwd_E, 32'hBBBB_BBBB, "12. LW o MEM, WB ghi rs1: rs1 = WB");

        // 13. JAL ở MEM ghi x1: giá trị chuyển tiếp là PC + 4, không phải kết quả ALU.
        set_no_hazard; rd_M = 5'd1; result_src_M = 2'b10; #1;
        check(forward_a_E, 2'b10, "13. JAL o MEM: forward_a = 10");
        check(rs1_fwd_E, 32'h0000_0040, "13. JAL o MEM: rs1 = PC + 4");

        // 14. Lệnh ở WB không ghi (wb_write_en = 0): không chuyển tiếp.
        set_no_hazard; rd_W = 5'd1; wb_write_en = 1'b0; #1;
        check(forward_a_E, 2'b00, "14. WB khong ghi: 00");

        // ---------------- Phần B: chuyển tiếp vào ID ----------------

        // 15. WB không ghi thanh ghi lệnh ở ID đọc: dùng Register File.
        set_no_hazard; #1;
        check(rs1_value_D, 32'h3333_3333, "15. ID: rs1 lay tu Register File");
        check(rs2_value_D, 32'h4444_4444, "15. ID: rs2 lay tu Register File");

        // 16. WB ghi x3, lệnh ở ID đọc x3 làm rs1: lấy write_data_W.
        set_no_hazard; rd_W = 5'd3; #1;
        check(rs1_value_D, 32'hBBBB_BBBB, "16. WB ghi rs1 cua ID: rs1 = write_data_W");
        check(rs2_value_D, 32'h4444_4444, "16. WB ghi rs1 cua ID: rs2 khong doi");

        // 17. WB ghi x4, lệnh ở ID đọc x4 làm rs2: lấy write_data_W.
        set_no_hazard; rd_W = 5'd4; #1;
        check(rs2_value_D, 32'hBBBB_BBBB, "17. WB ghi rs2 cua ID: rs2 = write_data_W");

        // 18. Trùng số thanh ghi nhưng WB không ghi: dùng Register File.
        set_no_hazard; rd_W = 5'd3; wb_write_en = 1'b0; #1;
        check(rs1_value_D, 32'h3333_3333, "18. WB khong ghi: rs1 lay Register File");

        set_no_hazard; rd_M = 5'd1; result_src_M = 2'b11; #1;
        check(forward_a_E, 2'b00, "19. Reserved result source: no MEM forwarding");

        $display("==================================================");
        $display("   TONG KET FORWARDING_UNIT_TB: %0d PASSED, %0d FAILED", passed, failed);
        $display("==================================================");
        if (failed != 0) $fatal(1, "Forwarding checks failed");
        $finish;
    end
endmodule
