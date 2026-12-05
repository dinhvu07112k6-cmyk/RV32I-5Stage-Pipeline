`timescale 1ns/1ps

// Kiểm thử độc lập thanh ghi pipeline IF/ID (rtl/pipeline/pipe_if_id.v).
// Gom toàn bộ đầu vào/đầu ra thành một vector 65 bit {valid, pc, instr} để:
// - Reset đồng bộ: mọi đầu ra về 0 tại cạnh lên, kể cả khi đầu vào khác 0.
// - Chỉ chốt tại cạnh lên; giữa chu kỳ đầu ra giữ nguyên.
// - Walking one qua từng bit: phát hiện dây nối nhầm hoặc đảo vị trí.
// - 300 chu kỳ ngẫu nhiên (có cả valid = 0) và reset giữa lúc chạy.
// - Hazard: stall_D giữ nguyên, flush_D xóa thành ô trống; ưu tiên rst > flush > stall.
//   300 chu kỳ ngẫu nhiên rst/flush/stall/đầu vào so với mô hình tham chiếu.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_pipe_if_id_full (1285 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 1285, kết thúc ở 6870 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            clk, rst, stall_D, flush_D, in_vec, out_vec.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "chot tai canh len", "giu giua chu ky"
//         -> IF/ID không chốt ở cạnh lên, hoặc đổi giữa chu kỳ.
//     "walking one"
//         -> nối nhầm một bit giữa {valid, pc, instr}: so thực tế với mong đợi để thấy bit nào.
//     "stall ..."
//         -> stall_D không giữ nguyên đầu ra.
//     "flush ..."
//         -> flush_D không biến đầu ra thành ô trống (out_vec = 0).
//     "flush thang stall", "reset thang stall"
//         -> sai thứ tự ưu tiên rst > flush > stall.
//     "reset ...", "bat/nha ... chua co canh len"
//         -> reset/stall/flush tác dụng ngay thay vì chờ cạnh lên.
//     "ngau nhien rst/flush/stall"
//         -> tổ hợp nào đó sai: đọc t= rồi xem rst, flush_D, stall_D tại đó.
module tb_pipe_if_id_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pipe_if_id_full.vcd");
        $dumpvars(0, tb_pipe_if_id_full);
    end
`endif

    localparam W = 65;

    reg          clk, rst;
    reg          stall_D, flush_D;
    reg  [W-1:0] in_vec;
    wire         valid_D;
    wire [31:0]  pc_D, instr_D;
    wire [W-1:0] out_vec = {valid_D, pc_D, instr_D};

    pipe_if_id dut (
        .clk(clk), .rst(rst), .stall_D(stall_D), .flush_D(flush_D),
        .valid_F(in_vec[64]), .pc_F(in_vec[63:32]), .instr_F(in_vec[31:0]),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [W-1:0] held, one, model;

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
            if (fail_count == 0) $display("RESULT: PASS tb_pipe_if_id_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pipe_if_id_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    function [W-1:0] random_vec(input dummy);
        random_vec = {$random, $random, $random};
    endfunction

    initial begin
        clk = 0; rst = 1; stall_D = 0; flush_D = 0; in_vec = {W{1'b1}}; one = 1;

        // 1. Reset đồng bộ.
        @(posedge clk); #1; check("reset: dau ra = 0", out_vec, 0);
        @(posedge clk); #1; check("giu reset: van = 0", out_vec, 0);

        // 2. Nhả reset giữa chu kỳ, chốt tại cạnh lên kế tiếp.
        @(negedge clk);
        rst = 0; in_vec = {1'b1, 32'h00000000, 32'h00500093}; #1;
        check("nha reset chua co canh len", out_vec, 0);
        @(posedge clk); #1;
        check("chot lenh dau tien", out_vec, in_vec);

        // 3. Walking one qua toàn bộ 65 bit.
        for (i = 0; i < W; i = i + 1) begin
            @(negedge clk); in_vec = one << i;
            @(posedge clk); #1; check("walking one", out_vec, in_vec);
        end

        // 4. Ngẫu nhiên: kiểm tra giữ giá trị giữa chu kỳ và chốt tại cạnh lên.
        for (i = 0; i < 300; i = i + 1) begin
            @(negedge clk);
            held = out_vec;
            in_vec = random_vec(0); #1;
            check("giu giua chu ky", out_vec, held);
            @(posedge clk); #1;
            check("chot tai canh len", out_vec, in_vec);
        end

        // 5. Ô trống (valid = 0) vẫn chuyển PC/lệnh; tầng sau chặn bằng valid.
        @(negedge clk); in_vec = {1'b0, 32'h00000010, 32'h002081b3};
        @(posedge clk); #1; check("o trong di qua nguyen ven", out_vec, in_vec);

        // 6. Reset giữa lúc chạy.
        @(negedge clk);
        held = out_vec;
        rst = 1; in_vec = random_vec(0); #1;
        check("bat reset chua co canh len", out_vec, held);
        @(posedge clk); #1;
        check("reset giua luc chay", out_vec, 0);
        @(negedge clk); rst = 0;
        @(posedge clk); #1;
        check("chay lai sau reset", out_vec, in_vec);

        // 7. Stall: giữ nguyên lệnh ở ID dù IF đưa lệnh mới, kể cả nhiều chu kỳ liên tiếp.
        @(negedge clk); in_vec = {1'b1, 32'h00000040, 32'h00728333};
        @(posedge clk); #1; held = out_vec;
        @(negedge clk); stall_D = 1; in_vec = {1'b1, 32'h00000044, 32'h40208433}; #1;
        check("bat stall chua co canh len", out_vec, held);
        @(posedge clk); #1; check("stall giu nguyen", out_vec, held);
        @(negedge clk); in_vec = random_vec(0);
        @(posedge clk); #1; check("stall chu ky thu 2", out_vec, held);
        @(negedge clk); stall_D = 0; #1;
        check("nha stall chua co canh len", out_vec, held);
        @(posedge clk); #1; check("het stall: chot lenh moi", out_vec, in_vec);

        // 8. Stall giữ cả ô trống (valid = 0), không biến nó thành lệnh thật.
        @(negedge clk); in_vec = {1'b0, 32'h00000048, 32'h00000013};
        @(posedge clk); #1;
        @(negedge clk); stall_D = 1; in_vec = {1'b1, 32'h0000004C, 32'h002081b3};
        @(posedge clk); #1;
        check("stall giu o trong", out_vec, {1'b0, 32'h00000048, 32'h00000013});
        @(negedge clk); stall_D = 0;

        // 9. Flush: xóa thành ô trống; chỉ có tác dụng tại cạnh lên.
        @(negedge clk); in_vec = {1'b1, 32'h00000050, 32'h00a00093};
        @(posedge clk); #1; held = out_vec;
        @(negedge clk); flush_D = 1; in_vec = random_vec(0); #1;
        check("bat flush chua co canh len", out_vec, held);
        @(posedge clk); #1; check("flush: o trong", out_vec, 0);
        @(posedge clk); #1; check("flush 2 chu ky: van o trong", out_vec, 0);

        // 10. Flush thắng stall (lệnh nhảy ở EX xóa lệnh đang bị giữ ở ID).
        @(negedge clk); flush_D = 0; in_vec = {1'b1, 32'h00000060, 32'h00100113};
        @(posedge clk); #1;
        @(negedge clk); flush_D = 1; stall_D = 1;
        @(posedge clk); #1; check("flush thang stall", out_vec, 0);

        // 11. Reset thắng flush và stall.
        @(negedge clk); flush_D = 0; stall_D = 0; in_vec = {1'b1, 32'h00000064, 32'h00100113};
        @(posedge clk); #1;
        @(negedge clk); rst = 1; stall_D = 1;
        @(posedge clk); #1; check("reset thang stall", out_vec, 0);
        @(negedge clk); flush_D = 1;
        @(posedge clk); #1; check("reset cung flush", out_vec, 0);
        @(negedge clk); rst = 0; flush_D = 0; stall_D = 0;

        // 12. Ngẫu nhiên rst/flush/stall/đầu vào, so với mô hình tham chiếu.
        @(posedge clk); #1; model = out_vec;
        for (i = 0; i < 300; i = i + 1) begin
            @(negedge clk);
            rst = ($random % 16) == 0;
            flush_D = ($random % 5) == 0;
            stall_D = ($random % 3) == 0;
            in_vec = random_vec(0); #1;
            check("ngau nhien: giu giua chu ky", out_vec, model);
            if (rst || flush_D) model = 0;
            else if (!stall_D)  model = in_vec;
            @(posedge clk); #1;
            check("ngau nhien rst/flush/stall", out_vec, model);
        end
        @(negedge clk); rst = 0; flush_D = 0; stall_D = 0;

        report;
    end

endmodule
