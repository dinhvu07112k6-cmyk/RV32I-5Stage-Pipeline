`timescale 1ns/1ps

// Kiểm thử độc lập Control Unit (rtl/common/control_unit.v).
// - 16 lệnh V1 có bảng tín hiệu điều khiển viết tay.
// - Lệnh I-type, LW, SW, BEQ, JAL phải bỏ qua funct7 (đó là bit immediate).
// - Quét toàn bộ 128 opcode x 8 funct3 x 6 funct7: lệnh không hỗ trợ không được
//   ghi thanh ghi, đọc/ghi bộ nhớ, rẽ nhánh hoặc nhảy.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_control_unit_full (6174 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 6174, kết thúc ở 6174 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.act, check.exp (Hex);
//            opcode, funct3, funct7, actual, expected.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "ADD", "SUB", ..., "JAL"
//         -> bảng giải mã sai ở lệnh đó; so từng bit theo thứ tự
//            {reg_write, alu_src, alu_ctrl[3:0], mem_read, mem_write, result_src[1:0], branch, jump}.
//     "... offset am", "ADDI imm am"
//         -> Control Unit xét funct7 cho lệnh I/S/B/J (funct7 ở đó là bit imm).
//     "SRA", "MUL", "LB", "SB" ...
//         -> lệnh ngoài V1 không bị chặn (giải mã nhầm thành lệnh gần giống).
//     "quet: lenh khong ho tro"
//         -> có tổ hợp opcode/funct lạ vẫn bật ghi, đọc/ghi RAM, rẽ nhánh hoặc nhảy.
//     "quet: lenh ho tro"
//         -> lệnh V1 giải mã sai với một giá trị funct7 nào đó.
module tb_control_unit_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_control_unit_full.vcd");
        $dumpvars(0, tb_control_unit_full);
    end
`endif

    reg  [6:0] opcode;
    reg  [2:0] funct3;
    reg  [6:0] funct7;
    wire       reg_write, alu_src, mem_read, mem_write, branch, jump;
    wire [3:0] alu_ctrl;
    wire [1:0] result_src;

    control_unit dut (
        .opcode(opcode), .funct3(funct3), .funct7(funct7),
        .reg_write(reg_write), .alu_src(alu_src), .alu_ctrl(alu_ctrl),
        .mem_read(mem_read), .mem_write(mem_write), .result_src(result_src),
        .branch(branch), .jump(jump)
    );

    // Thứ tự bit: reg_write, alu_src, alu_ctrl[3:0], mem_read, mem_write,
    //             result_src[1:0], branch, jump
    wire [11:0] actual = {reg_write, alu_src, alu_ctrl, mem_read, mem_write,
                          result_src, branch, jump};
    // Các tín hiệu gây tác dụng phụ (ghi thanh ghi, bộ nhớ, đổi PC).
    wire [4:0] side_effects = {reg_write, mem_read, mem_write, branch, jump};

    integer pass_count = 0;
    integer fail_count = 0;
    integer op, f3, k;
    reg [6:0] f7_list [0:5];
    reg supported;
    reg [11:0] expected;

    task check(input [8*48-1:0] name, input [255:0] act, input [255:0] exp);
        begin
            if (act === exp) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: op=%b f3=%b f7=%b thực tế=%0h, mong đợi=%0h",
                             $time, name, opcode, funct3, funct7, act, exp);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_control_unit_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_control_unit_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Ghép bộ tín hiệu mong đợi.
    function [11:0] ctrl(input rw, input asrc, input [3:0] actl, input mr, input mw,
                         input [1:0] rsrc, input br, input jp);
        ctrl = {rw, asrc, actl, mr, mw, rsrc, br, jp};
    endfunction

    // Mô hình tham chiếu: bảng 16 lệnh V1. Trả về supported = 0 nếu không hỗ trợ.
    task reference(input [6:0] o, input [2:0] f, input [6:0] s7);
        begin
            supported = 1'b1;
            expected  = 12'd0;
            case (o)
                7'b0110011: case ({s7, f})
                    10'b0000000_000: expected = ctrl(1,0,4'd0,0,0,2'b00,0,0); // ADD
                    10'b0100000_000: expected = ctrl(1,0,4'd1,0,0,2'b00,0,0); // SUB
                    10'b0000000_111: expected = ctrl(1,0,4'd2,0,0,2'b00,0,0); // AND
                    10'b0000000_110: expected = ctrl(1,0,4'd3,0,0,2'b00,0,0); // OR
                    10'b0000000_100: expected = ctrl(1,0,4'd4,0,0,2'b00,0,0); // XOR
                    10'b0000000_010: expected = ctrl(1,0,4'd5,0,0,2'b00,0,0); // SLT
                    10'b0000000_001: expected = ctrl(1,0,4'd6,0,0,2'b00,0,0); // SLL
                    10'b0000000_101: expected = ctrl(1,0,4'd7,0,0,2'b00,0,0); // SRL
                    default: supported = 1'b0;
                endcase
                7'b0010011: case (f)
                    3'b000: expected = ctrl(1,1,4'd0,0,0,2'b00,0,0); // ADDI
                    3'b111: expected = ctrl(1,1,4'd2,0,0,2'b00,0,0); // ANDI
                    3'b110: expected = ctrl(1,1,4'd3,0,0,2'b00,0,0); // ORI
                    3'b010: expected = ctrl(1,1,4'd5,0,0,2'b00,0,0); // SLTI
                    default: supported = 1'b0;
                endcase
                7'b0000011: if (f == 3'b010) expected = ctrl(1,1,4'd0,1,0,2'b01,0,0); else supported = 1'b0; // LW
                7'b0100011: if (f == 3'b010) expected = ctrl(0,1,4'd0,0,1,2'b00,0,0); else supported = 1'b0; // SW
                7'b1100011: if (f == 3'b000) expected = ctrl(0,0,4'd1,0,0,2'b00,1,0); else supported = 1'b0; // BEQ
                7'b1101111: expected = ctrl(1,0,4'd0,0,0,2'b10,0,1);                                         // JAL
                default: supported = 1'b0;
            endcase
        end
    endtask

    task apply(input [8*48-1:0] name, input [6:0] o, input [2:0] f, input [6:0] s7, input [11:0] exp);
        begin
            opcode = o; funct3 = f; funct7 = s7; #1;
            check(name, actual, exp);
        end
    endtask

    initial begin
        // 1. Bảng 16 lệnh viết tay (độc lập với mô hình tham chiếu).
        apply("ADD",  7'b0110011, 3'b000, 7'b0000000, 12'h800);
        apply("SUB",  7'b0110011, 3'b000, 7'b0100000, 12'h840);
        apply("AND",  7'b0110011, 3'b111, 7'b0000000, 12'h880);
        apply("OR",   7'b0110011, 3'b110, 7'b0000000, 12'h8C0);
        apply("XOR",  7'b0110011, 3'b100, 7'b0000000, 12'h900);
        apply("SLT",  7'b0110011, 3'b010, 7'b0000000, 12'h940);
        apply("SLL",  7'b0110011, 3'b001, 7'b0000000, 12'h980);
        apply("SRL",  7'b0110011, 3'b101, 7'b0000000, 12'h9C0);
        apply("ADDI", 7'b0010011, 3'b000, 7'b0000000, 12'hC00);
        apply("ANDI", 7'b0010011, 3'b111, 7'b0000000, 12'hC80);
        apply("ORI",  7'b0010011, 3'b110, 7'b0000000, 12'hCC0);
        apply("SLTI", 7'b0010011, 3'b010, 7'b0000000, 12'hD40);
        apply("LW",   7'b0000011, 3'b010, 7'b0000000, 12'hC24);
        apply("SW",   7'b0100011, 3'b010, 7'b0000000, 12'h410);
        apply("BEQ",  7'b1100011, 3'b000, 7'b0000000, 12'h042);
        apply("JAL",  7'b1101111, 3'b000, 7'b0000000, 12'h809);

        // 2. funct7 là bit immediate: ADDI số âm, SW/BEQ/JAL offset âm vẫn giải mã đúng.
        apply("ADDI imm am (f7=7F)", 7'b0010011, 3'b000, 7'b1111111, 12'hC00);
        apply("LW offset am",        7'b0000011, 3'b010, 7'b1111111, 12'hC24);
        apply("SW offset am",        7'b0100011, 3'b010, 7'b1111111, 12'h410);
        apply("BEQ offset am",       7'b1100011, 3'b000, 7'b1111111, 12'h042);
        apply("JAL funct3 bat ky",   7'b1101111, 3'b101, 7'b1010101, 12'h809);

        // 3. Một số lệnh RV32I ngoài V1 phải bị bỏ qua.
        apply("SRA",   7'b0110011, 3'b101, 7'b0100000, 12'h000);
        apply("MUL",   7'b0110011, 3'b000, 7'b0000001, 12'h000);
        apply("LB",    7'b0000011, 3'b000, 7'b0000000, 12'h000);
        apply("SB",    7'b0100011, 3'b000, 7'b0000000, 12'h000);
        apply("BNE",   7'b1100011, 3'b001, 7'b0000000, 12'h000);
        apply("LUI",   7'b0110111, 3'b000, 7'b0000000, 12'h000);
        apply("AUIPC", 7'b0010111, 3'b000, 7'b0000000, 12'h000);
        apply("JALR",  7'b1100111, 3'b000, 7'b0000000, 12'h000);
        apply("ECALL", 7'b1110011, 3'b000, 7'b0000000, 12'h000);

        // 4. Quét toàn bộ: lệnh hỗ trợ khớp bảng, lệnh khác không có tác dụng phụ.
        f7_list[0] = 7'b0000000; f7_list[1] = 7'b0100000; f7_list[2] = 7'b0000001;
        f7_list[3] = 7'b1111111; f7_list[4] = 7'b1010101; f7_list[5] = 7'b0101010;
        for (op = 0; op < 128; op = op + 1)
            for (f3 = 0; f3 < 8; f3 = f3 + 1)
                for (k = 0; k < 6; k = k + 1) begin
                    opcode = op; funct3 = f3; funct7 = f7_list[k];
                    reference(opcode, funct3, funct7);
                    #1;
                    if (supported)
                        check("quet: lenh ho tro", actual, expected);
                    else
                        check("quet: lenh khong ho tro", side_effects, 5'b0);
                end

        report;
    end

endmodule
