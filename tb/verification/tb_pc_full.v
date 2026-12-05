`timescale 1ns/1ps

// Kiểm thử độc lập thanh ghi PC (rtl/common/pc.v).
// - Reset đồng bộ mức 1: PC về 0 tại cạnh lên, không đổi giữa chu kỳ.
// - PC chỉ cập nhật tại cạnh lên, giữ nguyên khi pc_next đổi giữa chu kỳ.
// - Reset được ưu tiên hơn pc_next; chạy chuỗi PC + 4 và giá trị ngẫu nhiên.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_pc_full (97 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 97, kết thúc ở 746 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            clk, rst, pc_next, pc_out.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "reset chua co canh len", "nha reset chua co canh len"
//         -> reset không đồng bộ (PC đổi ngay, không chờ cạnh lên).
//     "giu gia tri giua chu ky"
//         -> PC đổi giữa chu kỳ theo pc_next (không phải thanh ghi).
//     "reset uu tien hon pc_next"
//         -> xét pc_next trước rst.
//     "PC + 4", "nap pc_next"
//         -> không chốt đúng pc_next ở cạnh lên.
module tb_pc_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pc_full.vcd");
        $dumpvars(0, tb_pc_full);
    end
`endif

    reg         clk, rst;
    reg  [31:0] pc_next;
    wire [31:0] pc_out;

    pc dut (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_out));

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] value;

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
            if (fail_count == 0) $display("RESULT: PASS tb_pc_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pc_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    initial begin
        clk = 0; rst = 1; pc_next = 32'hDEADBEEC;

        // 1. Reset: PC = 0 dù pc_next khác 0.
        @(posedge clk); #1;
        check("reset dua PC ve 0", pc_out, 32'd0);
        @(posedge clk); #1;
        check("giu reset van la 0", pc_out, 32'd0);

        // 2. Nhả reset giữa chu kỳ: PC chưa đổi, tới cạnh lên mới nhận pc_next.
        @(negedge clk);
        rst = 0; pc_next = 32'd4; #1;
        check("nha reset chua co canh len", pc_out, 32'd0);
        @(posedge clk); #1;
        check("PC = 4", pc_out, 32'd4);

        // 3. Chuỗi PC + 4 trong 20 chu kỳ, kiểm tra cả lúc giữa chu kỳ.
        for (i = 0; i < 20; i = i + 1) begin
            @(negedge clk);
            value = pc_out;
            pc_next = pc_out + 32'd4; #1;
            check("giu gia tri giua chu ky", pc_out, value);
            @(posedge clk); #1;
            check("PC + 4", pc_out, value + 32'd4);
        end

        // 4. Nhảy tới giá trị bất kỳ (mô phỏng rẽ nhánh), gồm giá trị biên.
        for (i = 0; i < 50; i = i + 1) begin
            @(negedge clk);
            case (i)
                0: value = 32'hFFFFFFFC;
                1: value = 32'h00000000;
                2: value = 32'h80000000;
                default: value = $random;
            endcase
            pc_next = value;
            @(posedge clk); #1;
            check("nap pc_next", pc_out, value);
        end

        // 5. Bật reset giữa chu kỳ: PC giữ giá trị cũ tới cạnh lên rồi về 0.
        @(negedge clk);
        value = pc_out;
        rst = 1; pc_next = 32'h00000100; #1;
        check("reset chua co canh len", pc_out, value);
        @(posedge clk); #1;
        check("reset uu tien hon pc_next", pc_out, 32'd0);

        // 6. Nhả reset lần hai, PC chạy lại bình thường.
        @(negedge clk);
        rst = 0; pc_next = 32'h00000040;
        @(posedge clk); #1;
        check("chay lai sau reset", pc_out, 32'h00000040);

        report;
    end

endmodule
