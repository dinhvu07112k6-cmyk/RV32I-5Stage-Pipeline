`timescale 1ns/1ps

// Kiểm thử độc lập khối WB (rtl/pipeline/pipeline_writeback.v).
// - result_src chọn đúng nguồn: 00 ALU, 01 dữ liệu LW, 10 PC + 4, 11 xuất 0.
// - Quét đủ tổ hợp rst x valid x reg_write x rd (0, 1, 15, 31) x result_src:
//   wb_write_en = !rst && valid && reg_write && rd != 0 && result_src != 11.
// - 500 vector dữ liệu ngẫu nhiên.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_pipeline_writeback_full (1261 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 1261, kết thúc ở 632 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            rst, valid_W, reg_write_W, rd_W, result_src_W, alu_result_W, mem_data_W,
//            pc_plus4_W, write_data_W, wb_write_en.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "ALU (R/I-type)", "du lieu LW", "PC+4 cua JAL"
//         -> result_src chọn nhầm nguồn (00 ALU, 01 LW, 10 PC + 4).
//     "ma 11 xuat 0", "ma 11 chan ghi"
//         -> result_src = 11 không xuất 0 hoặc vẫn ghi.
//     "quet wb_write_en", "ngau nhien wb_write_en"
//         -> thiếu một điều kiện trong
//            wb_write_en = !rst && valid && reg_write && rd != 0 && result_src != 11;
//            đọc rst= v= rw= rd= src= trong dòng FAIL để biết điều kiện nào.
module tb_pipeline_writeback_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pipeline_writeback_full.vcd");
        $dumpvars(0, tb_pipeline_writeback_full);
    end
`endif

    reg         rst, valid_W, reg_write_W;
    reg  [4:0]  rd_W;
    reg  [1:0]  result_src_W;
    reg  [31:0] alu_result_W, mem_data_W, pc_plus4_W;
    wire [31:0] write_data_W;
    wire        wb_write_en;

    pipeline_writeback dut (
        .rst(rst), .valid_W(valid_W), .reg_write_W(reg_write_W),
        .rd_W(rd_W), .result_src_W(result_src_W),
        .alu_result_W(alu_result_W), .mem_data_W(mem_data_W), .pc_plus4_W(pc_plus4_W),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    integer pass_count = 0;
    integer fail_count = 0;
    integer i, combo, r;
    reg [4:0] rd_list [0:3];

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h | rst=%b v=%b rw=%b rd=%0d src=%b",
                             $time, name, actual, expected, rst, valid_W, reg_write_W, rd_W, result_src_W);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_pipeline_writeback_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pipeline_writeback_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    function [31:0] ref_data(input [1:0] src);
        case (src)
            2'b00: ref_data = alu_result_W;
            2'b01: ref_data = mem_data_W;
            2'b10: ref_data = pc_plus4_W;
            default: ref_data = 32'd0;
        endcase
    endfunction

    initial begin
        alu_result_W = 32'h11223344; mem_data_W = 32'h89ABCDEF; pc_plus4_W = 32'h00000024;
        rd_list[0] = 5'd0; rd_list[1] = 5'd1; rd_list[2] = 5'd15; rd_list[3] = 5'd31;

        // 1. Ba nguồn dữ liệu của lệnh hợp lệ.
        rst = 0; valid_W = 1; reg_write_W = 1; rd_W = 5'd5;
        result_src_W = 2'b00; #1; check("ALU (R/I-type)", write_data_W, 32'h11223344);
        result_src_W = 2'b01; #1; check("du lieu LW",     write_data_W, 32'h89ABCDEF);
        result_src_W = 2'b10; #1; check("PC+4 cua JAL",   write_data_W, 32'h00000024);
        result_src_W = 2'b11; #1; check("ma 11 xuat 0",   write_data_W, 32'd0);
        check("ma 11 chan ghi", wb_write_en, 1'b0);

        // 2. Quét toàn bộ điều kiện cho phép ghi.
        for (combo = 0; combo < 8; combo = combo + 1)
            for (r = 0; r < 4; r = r + 1)
                for (i = 0; i < 4; i = i + 1) begin
                    rst = combo[2]; valid_W = combo[1]; reg_write_W = combo[0];
                    rd_W = rd_list[r]; result_src_W = i; #1;
                    check("quet wb_write_en", wb_write_en,
                          !rst && valid_W && reg_write_W && rd_W != 0 && result_src_W != 2'b11);
                    check("quet write_data", write_data_W, ref_data(result_src_W));
                end

        // 3. Ngẫu nhiên.
        for (i = 0; i < 500; i = i + 1) begin
            rst = ($random % 8 == 0); valid_W = $random; reg_write_W = $random;
            rd_W = $random; result_src_W = $random;
            alu_result_W = $random; mem_data_W = $random; pc_plus4_W = $random; #1;
            check("ngau nhien write_data", write_data_W, ref_data(result_src_W));
            check("ngau nhien wb_write_en", wb_write_en,
                  !rst && valid_W && reg_write_W && rd_W != 0 && result_src_W != 2'b11);
        end

        report;
    end

endmodule
