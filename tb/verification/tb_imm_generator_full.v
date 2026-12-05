`timescale 1ns/1ps

// Kiểm thử độc lập Immediate Generator (rtl/common/imm_generator.v).
// - Mã lệnh thật (I, S, B, J) với immediate dương, âm, lớn nhất, nhỏ nhất.
// - Lệnh không dùng immediate (R-type, opcode khác) cho 0.
// - 2000 mã lệnh ngẫu nhiên so với mô hình tham chiếu theo đặc tả RV32I.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_imm_generator_full (2025 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 2025, kết thúc ở 2025 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            instr, imm_ext.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "ADDI x2,x0,-3", "... = -2048"
//         -> không mở rộng dấu (ra 0x00000FFD thay vì 0xFFFFFFFD).
//     "SW ..."
//         -> không ghép hai mảnh imm [31:25] và [11:7].
//     "BEQ ..."
//         -> sai thứ tự bit B-type {[31], [7], [30:25], [11:8], 0}.
//     "JAL ..."
//         -> sai thứ tự bit J-type {[31], [19:12], [20], [30:21], 0}.
//     "R-type ...", "LUI", "JALR"
//         -> lệnh không dùng imm không trả về 0.
//     "ngau nhien"
//         -> đọc instr= trong dòng FAIL, xem opcode (7 bit thấp) để biết khuôn nào sai.
module tb_imm_generator_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_imm_generator_full.vcd");
        $dumpvars(0, tb_imm_generator_full);
    end
`endif

    reg  [31:0] instr;
    wire [31:0] imm_ext;

    imm_generator dut (.instr(instr), .imm_ext(imm_ext));

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: instr=%h thực tế=%0h, mong đợi=%0h",
                             $time, name, instr, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_imm_generator_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_imm_generator_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Mô hình tham chiếu theo bảng định dạng lệnh RV32I.
    function [31:0] ref_imm(input [31:0] w);
        case (w[6:0])
            7'b0010011, 7'b0000011: ref_imm = {{20{w[31]}}, w[31:20]};
            7'b0100011:             ref_imm = {{20{w[31]}}, w[31:25], w[11:7]};
            7'b1100011:             ref_imm = {{19{w[31]}}, w[31], w[7], w[30:25], w[11:8], 1'b0};
            7'b1101111:             ref_imm = {{11{w[31]}}, w[31], w[19:12], w[20], w[30:21], 1'b0};
            default:                ref_imm = 32'd0;
        endcase
    endfunction

    task apply(input [8*48-1:0] name, input [31:0] w, input [31:0] expected);
        begin
            instr = w; #1;
            check(name, imm_ext, expected);
        end
    endtask

    reg [6:0] opcodes [0:5];

    initial begin
        // I-type (ADDI, ANDI, LW).
        apply("ADDI x1,x0,10",       32'h00a00093, 32'd10);
        apply("ADDI x2,x0,-3",       32'hffd00113, 32'hFFFFFFFD);
        apply("ANDI x14,x3,60",      32'h03c1f713, 32'd60);
        apply("ADDI imm = 2047",     32'h7ff00093, 32'h000007FF);
        apply("ADDI imm = -2048",    32'h80000093, 32'hFFFFF800);
        apply("LW x14,4(x0)",        32'h00402703, 32'd4);
        apply("LW x20,-4(x19)",      32'hffc9aa03, 32'hFFFFFFFC);
        // S-type (SW): immediate bị tách thành [31:25] và [11:7].
        apply("SW x3,4(x0)",         32'h00302223, 32'd4);
        apply("SW x2,-4(x19)",       32'hfe29ae23, 32'hFFFFFFFC);
        apply("SW imm = 2047",       32'h7e002fa3, 32'h000007FF);
        apply("SW imm = -2048",      32'h80002023, 32'hFFFFF800);
        // B-type (BEQ): bit 0 luôn bằng 0.
        apply("BEQ +8",              32'h00370463, 32'd8);
        apply("BEQ -4",              32'hfe0a8ee3, 32'hFFFFFFFC);
        apply("BEQ imm = 4094",      32'h7e000fe3, 32'h00000FFE);
        apply("BEQ imm = -4096",     32'h80000063, 32'hFFFFF000);
        apply("BEQ x0,x0,0 (halt)",  32'h00000063, 32'd0);
        // J-type (JAL): bit 0 luôn bằng 0.
        apply("JAL x16,+8",          32'h0080086f, 32'd8);
        apply("JAL x0,-8",           32'hff9ff06f, 32'hFFFFFFF8);
        apply("JAL x0,-28",          32'hfe5ff06f, 32'hFFFFFFE4);
        apply("JAL imm lon nhat",    32'h7ffff06f, 32'h000FFFFE);
        apply("JAL imm nho nhat",    32'h8000006f, 32'hFFF00000);
        // Không dùng immediate.
        apply("R-type ADD",          32'h002081b3, 32'd0);
        apply("R-type SUB",          32'h40208233, 32'd0);
        apply("LUI (khong ho tro)",  32'hfffff537, 32'd0);
        apply("JALR (khong ho tro)", 32'hfff080e7, 32'd0);

        // Ngẫu nhiên: giữ opcode thuộc từng nhóm, các bit còn lại ngẫu nhiên.
        opcodes[0] = 7'b0010011; opcodes[1] = 7'b0000011; opcodes[2] = 7'b0100011;
        opcodes[3] = 7'b1100011; opcodes[4] = 7'b1101111; opcodes[5] = 7'b0110011;
        for (i = 0; i < 2000; i = i + 1) begin
            instr = $random;
            if (i % 8 != 7) instr[6:0] = opcodes[i % 6];   // 1/8 số lệnh giữ opcode ngẫu nhiên
            #1;
            check("ngau nhien", imm_ext, ref_imm(instr));
        end

        report;
    end

endmodule
