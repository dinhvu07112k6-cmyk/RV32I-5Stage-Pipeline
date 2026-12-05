`timescale 1ns/1ps

// Kiểm thử độc lập ALU (rtl/common/alu.v).
// - Trường hợp biên của 8 phép toán V1 và cờ zero.
// - Mã alu_ctrl không hỗ trợ (8..15) cho kết quả 0.
// - 800 vector ngẫu nhiên (100 cho mỗi phép toán) so với mô hình tham chiếu.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_alu_full (1660 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 1660, kết thúc ở 830 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            alu_ctrl, src_a, src_b, alu_result, zero.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "ADD tran ...", "SUB tran ..."
//         -> cộng/trừ không quay vòng 32 bit đúng.
//     "SLT -1 < 1", "SLT min < max"
//         -> SLT so sánh không dấu (phải có dấu).
//     "SLL dung b[4:0]...", "SRL dung b[4:0]..."
//         -> dịch theo cả 32 bit src_b thay vì 5 bit thấp.
//     "SRL logic"
//         -> dịch số học (chép bit dấu) thay vì dịch logic.
//     "ma khong ho tro"
//         -> alu_ctrl 8..15 không trả về 0 (thiếu nhánh default).
//     "... zero"
//         -> cờ zero không bằng (alu_result == 0).
//     "ngau nhien"
//         -> sai ở một phép: đọc ctrl= trong dòng FAIL để biết phép nào.
module tb_alu_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_alu_full.vcd");
        $dumpvars(0, tb_alu_full);
    end
`endif

    reg  [3:0]  alu_ctrl;
    reg  [31:0] src_a, src_b;
    wire [31:0] alu_result;
    wire        zero;

    alu alu (
        .alu_ctrl(alu_ctrl), .src_a(src_a), .src_b(src_b),
        .alu_result(alu_result), .zero(zero)
    );

    // ---------------- Bộ đếm kiểm tra ----------------
    integer pass_count = 0;
    integer fail_count = 0;
    integer i, op;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h | ctrl=%0d a=%h b=%h",
                             $time, name, actual, expected, alu_ctrl, src_a, src_b);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_alu_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_alu_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // ---------------- Hàm hỗ trợ chạy kiểm thử random ----------------
    function [31:0] ref_alu(input [3:0] c, input [31:0] a, input [31:0] b);
        case (c)
            4'd0: ref_alu = a + b;
            4'd1: ref_alu = a - b;
            4'd2: ref_alu = a & b;
            4'd3: ref_alu = a | b;
            4'd4: ref_alu = a ^ b;
            4'd5: ref_alu = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
            4'd6: ref_alu = a << b[4:0];
            4'd7: ref_alu = a >> b[4:0];
            default: ref_alu = 32'd0;
        endcase
    endfunction

    // Áp một vector, kiểm tra kết quả mong đợi viết tay và cờ zero.
    task apply(input [8*48-1:0] name, input [3:0] c, input [31:0] a, input [31:0] b, input [31:0] expected);
        begin
            alu_ctrl = c; src_a = a; src_b = b;
            #1;
            check(name, alu_result, expected); // Kiểm tra xem nó có bằng kết quả mong đợi không
            check({name, " zero"}, zero, expected == 32'd0); // Kiểm tra cờ zero bật có đúng không
        end
    endtask

    initial begin
        // ADD: cộng thường, tràn bit 32 quay về 0, tràn số có dấu.
        apply("ADD 10+20",          4'd0, 32'd10,        32'd20,        32'd30);
        apply("ADD tran ve 0",      4'd0, 32'hFFFFFFFF,  32'd1,         32'd0);
        apply("ADD tran co dau",    4'd0, 32'h7FFFFFFF,  32'd1,         32'h80000000);
        apply("ADD so am",          4'd0, 32'hFFFFFFFD,  32'd10,        32'd7);
        // SUB: bằng nhau (zero = 1), mượn, tràn có dấu.
        apply("SUB 15-15",          4'd1, 32'd15,        32'd15,        32'd0);
        apply("SUB 0-1",            4'd1, 32'd0,         32'd1,         32'hFFFFFFFF);
        apply("SUB tran co dau",    4'd1, 32'h80000000,  32'd1,         32'h7FFFFFFF);
        // Logic.
        apply("AND",                4'd2, 32'hF0F0F0F0,  32'hFF00FF00,  32'hF000F000);
        apply("AND voi 0",          4'd2, 32'hFFFFFFFF,  32'd0,         32'd0);
        apply("OR",                 4'd3, 32'hF0F0F0F0,  32'h0F0F0F0F,  32'hFFFFFFFF);
        apply("XOR",                4'd4, 32'hAAAAAAAA,  32'hFFFFFFFF,  32'h55555555);
        apply("XOR x^x = 0",        4'd4, 32'h12345678,  32'h12345678,  32'd0);
        // SLT so sánh có dấu.
        apply("SLT -1 < 1",         4'd5, 32'hFFFFFFFF,  32'd1,         32'd1);
        apply("SLT 1 < -1",         4'd5, 32'd1,         32'hFFFFFFFF,  32'd0);
        apply("SLT min < max",      4'd5, 32'h80000000,  32'h7FFFFFFF,  32'd1);
        apply("SLT bang nhau",      4'd5, 32'd7,         32'd7,         32'd0);
        // SLL/SRL chỉ dùng 5 bit thấp của src_b, SRL là dịch logic.
        apply("SLL 1<<31",          4'd6, 32'd1,         32'd31,        32'h80000000);
        apply("SLL dung b[4:0]=0",  4'd6, 32'd1,         32'd32,        32'd1);
        apply("SLL 4 bit",          4'd6, 32'hFFFFFFFF,  32'd4,         32'hFFFFFFF0);
        apply("SRL logic",          4'd7, 32'h80000000,  32'd1,         32'h40000000);
        apply("SRL 31",             4'd7, 32'h80000000,  32'd31,        32'd1);
        apply("SRL dung b[4:0]=1",  4'd7, 32'h80000000,  32'd33,        32'h40000000);

        // Mã không hỗ trợ: kết quả 0, zero = 1.
        for (op = 8; op < 16; op = op + 1)
            apply("ma khong ho tro", op[3:0], 32'hDEADBEEF, 32'h12345678, 32'd0);

        // Ngẫu nhiên: 100 vector cho mỗi phép toán.
        for (op = 0; op < 8; op = op + 1) begin
            for (i = 0; i < 100; i = i + 1) begin
                alu_ctrl = op[3:0];
                src_a = $random;
                src_b = (i % 4 == 0) ? src_a : $random;   // thỉnh thoảng cho hai toán hạng bằng nhau
                #1;
                check("ngau nhien", alu_result, ref_alu(alu_ctrl, src_a, src_b));
                check("ngau nhien zero", zero, ref_alu(alu_ctrl, src_a, src_b) == 32'd0);
            end
        end

        report;
    end

endmodule
