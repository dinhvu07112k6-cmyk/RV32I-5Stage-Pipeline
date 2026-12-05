`timescale 1ns/1ps

// Kiểm thử độc lập khối EX (rtl/pipeline/pipeline_execute.v).
// - ALU: 8 phép toán V1 với alu_src = 0 (rs2) và 1 (imm), mã 8..15 cho 0.
// - store_data_E = rs2, pc_plus4_E = pc + 4, target_E = pc + imm (cả imm âm).
// - redirect_E: bảng chân lý đủ 16 tổ hợp valid/branch/jump/(rs1 == rs2).
// - Lệnh thật ADD, ADDI, LW, SW, BEQ (rẽ/không rẽ), JAL.
// - 3000 vector ngẫu nhiên so với mô hình tham chiếu.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_pipeline_execute_full (15071 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 15071, kết thúc ở 3635 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            valid_E, alu_src_E, branch_E, jump_E, alu_ctrl_E, pc_E, rs1_value_E,
//            rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E, redirect_E.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "ngau nhien alu"
//         -> alu_src chọn nhầm (src= trong dòng FAIL), hoặc ALU sai.
//     "ngau nhien store"
//         -> store_data_E lấy nhầm rs1 hoặc imm (phải là rs2).
//     "ngau nhien pc+4"
//         -> pc_plus4_E không bằng pc_E + 4.
//     "ngau nhien target"
//         -> target_E không bằng pc_E + imm (dùng PC + 4 hoặc rs1).
//     "bang chan ly redirect", "ngau nhien redirect"
//         -> điều kiện nhảy sai: phải là valid && (jump || (branch && rs1 == rs2)).
//     "BEQ dung rs1 == rs2 du ctrl = ADD"
//         -> BEQ dựa vào cờ zero của ALU thay vì so sánh rs1 == rs2.
//     "o trong khong re"
//         -> thiếu điều kiện valid_E khi nhảy.
//     "ma ALU khong ho tro"
//         -> alu_ctrl 8..15 không cho kết quả 0.
module tb_pipeline_execute_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pipeline_execute_full.vcd");
        $dumpvars(0, tb_pipeline_execute_full);
    end
`endif

    reg         valid_E, alu_src_E, branch_E, jump_E;
    reg  [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    reg  [3:0]  alu_ctrl_E;
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire        redirect_E;

    pipeline_execute dut (
        .valid_E(valid_E), .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .pc_E(pc_E), .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_ctrl_E(alu_ctrl_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    integer pass_count = 0;
    integer fail_count = 0;
    integer i, combo;
    reg [31:0] exp_alu, exp_plus4, exp_target;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h | ctrl=%0d src=%b rs1=%h rs2=%h imm=%h",
                             $time, name, actual, expected, alu_ctrl_E, alu_src_E, rs1_value_E, rs2_value_E, imm_E);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_pipeline_execute_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pipeline_execute_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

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

    // Đặt toàn bộ đầu vào của một lệnh.
    task set_in(input v, input asrc, input br, input jp, input [3:0] ctl,
                input [31:0] pc, input [31:0] a, input [31:0] b, input [31:0] imm);
        begin
            valid_E = v; alu_src_E = asrc; branch_E = br; jump_E = jp; alu_ctrl_E = ctl;
            pc_E = pc; rs1_value_E = a; rs2_value_E = b; imm_E = imm;
            #1;
        end
    endtask

    // So mọi đầu ra với giá trị mong đợi viết tay.
    task expect_all(input [8*48-1:0] name, input [31:0] alu, input [31:0] store,
                    input [31:0] plus4, input [31:0] target, input redirect);
        begin
            check({name, " alu"},      alu_result_E, alu);
            check({name, " store"},    store_data_E, store);
            check({name, " pc+4"},     pc_plus4_E,   plus4);
            check({name, " target"},   target_E,     target);
            check({name, " redirect"}, redirect_E,   redirect);
        end
    endtask

    initial begin
        // 1. Lệnh thật (giá trị điều khiển theo bảng control V1).
        //     v asrc br jp ctl  pc         rs1          rs2          imm
        set_in(1, 0, 0, 0, 4'd0, 32'h04, 32'd10,      32'd20,      32'd0);
        expect_all("ADD 10+20",        32'd30, 32'd20, 32'h08, 32'h04, 1'b0);
        set_in(1, 1, 0, 0, 4'd0, 32'h08, 32'd10,      32'd99,      32'hFFFFFFFD);
        expect_all("ADDI 10+(-3)",     32'd7,  32'd99, 32'h0C, 32'h05, 1'b0);
        set_in(1, 1, 0, 0, 4'd0, 32'h0C, 32'h100,     32'd0,       32'hFFFFFFFC);
        expect_all("LW dia chi 0x100-4", 32'hFC, 32'd0, 32'h10, 32'h08, 1'b0);
        set_in(1, 1, 0, 0, 4'd0, 32'h10, 32'd4,       32'hCAFEF00D, 32'd4);
        expect_all("SW du lieu = rs2", 32'd8, 32'hCAFEF00D, 32'h14, 32'h14, 1'b0);
        set_in(1, 0, 1, 0, 4'd1, 32'h20, 32'd15,      32'd15,      32'd12);
        expect_all("BEQ bang nhau: re", 32'd0, 32'd15, 32'h24, 32'h2C, 1'b1);
        set_in(1, 0, 1, 0, 4'd1, 32'h20, 32'd15,      32'd16,      32'd12);
        expect_all("BEQ khac: khong re", 32'hFFFFFFFF, 32'd16, 32'h24, 32'h2C, 1'b0);
        set_in(1, 0, 1, 0, 4'd1, 32'h20, 32'h80000005, 32'h00000005, 32'hFFFFFFF0);
        expect_all("BEQ chi khac bit 31", 32'h80000000, 32'h5, 32'h24, 32'h10, 1'b0);
        set_in(1, 0, 0, 1, 4'd0, 32'h40, 32'd0,       32'd0,       32'hFFFFFFE4);
        expect_all("JAL lui -28",      32'd0,  32'd0,  32'h44, 32'h24, 1'b1);
        set_in(1, 0, 0, 1, 4'd0, 32'hFFFFFFFC, 32'd0, 32'd0,       32'd8);
        expect_all("JAL tran dia chi", 32'd0,  32'd0,  32'h00, 32'h04, 1'b1);

        // 2. Bảng chân lý redirect: {valid, branch, jump, rs1 == rs2}.
        for (combo = 0; combo < 16; combo = combo + 1) begin
            set_in(combo[3], 0, combo[2], combo[1], 4'd1, 32'h100,
                   32'h1234, combo[0] ? 32'h1234 : 32'h4321, 32'h40);
            check("bang chan ly redirect", redirect_E,
                  combo[3] & (combo[1] | (combo[2] & combo[0])));
        end
        // So sánh bằng nhau không phụ thuộc alu_ctrl.
        set_in(1, 0, 1, 0, 4'd0, 32'h0, 32'd5, 32'd5, 32'h8);
        check("BEQ dung rs1 == rs2 du ctrl = ADD", redirect_E, 1'b1);
        // valid = 0 không được rẽ dù jump = 1.
        set_in(0, 0, 0, 1, 4'd0, 32'h0, 32'd0, 32'd0, 32'h8);
        check("o trong khong re", redirect_E, 1'b0);

        // 3. Mã ALU không hỗ trợ cho 0.
        for (combo = 8; combo < 16; combo = combo + 1) begin
            set_in(1, 0, 0, 0, combo[3:0], 32'h0, 32'hFFFFFFFF, 32'h1, 32'h0);
            check("ma ALU khong ho tro", alu_result_E, 32'd0);
        end

        // 4. Ngẫu nhiên: mọi đầu ra so với mô hình tham chiếu.
        for (i = 0; i < 3000; i = i + 1) begin
            set_in($random, $random, $random, $random, i % 8,
                   $random & 32'hFFFFFFFC, $random, (i % 5 == 0) ? 32'h0 : $random, $random);
            if (i % 5 == 0) begin rs2_value_E = rs1_value_E; #1; end
            exp_alu    = ref_alu(alu_ctrl_E, rs1_value_E, alu_src_E ? imm_E : rs2_value_E);
            exp_plus4  = pc_E + 32'd4;
            exp_target = pc_E + imm_E;
            check("ngau nhien alu",      alu_result_E, exp_alu);
            check("ngau nhien store",    store_data_E, rs2_value_E);
            check("ngau nhien pc+4",     pc_plus4_E,   exp_plus4);
            check("ngau nhien target",   target_E,     exp_target);
            check("ngau nhien redirect", redirect_E,
                  valid_E & (jump_E | (branch_E & (rs1_value_E == rs2_value_E))));
        end

        report;
    end

endmodule
