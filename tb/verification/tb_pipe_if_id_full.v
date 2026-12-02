`timescale 1ns/1ps

// Kiểm thử độc lập thanh ghi pipeline IF/ID (rtl/pipeline/pipe_if_id.v).
// Gom toàn bộ đầu vào/đầu ra thành một vector 65 bit {valid, pc, instr} để:
// - Reset đồng bộ: mọi đầu ra về 0 tại cạnh lên, kể cả khi đầu vào khác 0.
// - Chỉ chốt tại cạnh lên; giữa chu kỳ đầu ra giữ nguyên.
// - Walking one qua từng bit: phát hiện dây nối nhầm hoặc đảo vị trí.
// - 300 chu kỳ ngẫu nhiên (có cả valid = 0) và reset giữa lúc chạy.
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
    reg  [W-1:0] in_vec;
    wire         valid_D;
    wire [31:0]  pc_D, instr_D;
    wire [W-1:0] out_vec = {valid_D, pc_D, instr_D};

    pipe_if_id dut (
        .clk(clk), .rst(rst),
        .valid_F(in_vec[64]), .pc_F(in_vec[63:32]), .instr_F(in_vec[31:0]),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [W-1:0] held, one;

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
        clk = 0; rst = 1; in_vec = {W{1'b1}}; one = 1;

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

        report;
    end

endmodule
