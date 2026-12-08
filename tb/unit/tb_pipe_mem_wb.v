`timescale 1ns/1ps

module tb_pipe_mem_wb;
    reg clk = 0;
    reg rst = 1;
    reg valid_M = 1;
    reg reg_write_M = 1;
    reg [31:0] alu_result_M = 25;
    reg [31:0] mem_data_M = 50;
    reg [31:0] pc_plus4_M = 4;
    reg [4:0] rd_M = 3;
    reg [1:0] result_src_M = 1;

    wire valid_W, reg_write_W;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W;
    wire [4:0] rd_W;
    wire [1:0] result_src_W;

    reg [1:0] test_case = 0; // 0: khởi tạo; 1, 2, 3: ca kiểm thử.

    pipe_mem_wb dut (
        .clk(clk), .rst(rst),
        .valid_M(valid_M), .reg_write_M(reg_write_M),
        .alu_result_M(alu_result_M), .mem_data_M(mem_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .reg_write_W(reg_write_W),
        .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .result_src_W(result_src_W)
    );

    // Gộp các tín hiệu để kiểm tra toàn bộ đầu ra trong một phép so sánh.
    wire [104:0] outputs_W = {valid_W, reg_write_W, alu_result_W,
                              mem_data_W, pc_plus4_W, rd_W, result_src_W};
    wire [104:0] inputs_M = {valid_M, reg_write_M, alu_result_M,
                             mem_data_M, pc_plus4_M, rd_M, result_src_M};

    always #5 clk = ~clk; // Chu kỳ 10 ns, cạnh lên tại 5, 15, 25, 35 ns.

    initial begin
        $dumpfile("simulation/pipe_mem_wb.vcd");
        $dumpvars(0, tb_pipe_mem_wb);

        // 0-6 ns: reset khởi tạo, không tính thành testcase riêng.
        @(posedge clk);
        #1;
        if (outputs_W !== 105'd0)
            $fatal(1, "INIT FAIL");

        // Testcase1 (10-22 ns): chốt đúng tại cạnh lên, giữ giữa hai cạnh.
        // Mong đợi: chỉ cập nhật đầu ra tại cạnh lên clock.
        @(negedge clk); // 10 ns
        test_case = 1;
        rst = 0;
        #1; // 11 ns: tắt reset chưa làm đầu ra thay đổi.
        if (outputs_W !== 105'd0) $fatal(1, "Testcase1 FAIL");
        @(posedge clk);
        #1; // 16 ns: kiểm tra sau cạnh lên 15 ns, tránh tranh chấp với DUT.
        if (outputs_W !== inputs_M) $fatal(1, "Testcase1 FAIL");
        @(negedge clk); // 20 ns: đổi đầu vào để kiểm tra giữ đầu ra.
        valid_M = 0;
        alu_result_M = 75;
        mem_data_M = 100;
        pc_plus4_M = 8;
        rd_M = 5;
        result_src_M = 2;
        #1; // 21 ns: đầu ra vẫn là bộ dữ liệu cũ.
        if (outputs_W !== {1'b1, 1'b1, 32'd25, 32'd50, 32'd4, 5'd3, 2'd1})
            $fatal(1, "Testcase1 FAIL");
        $display("Testcase1 PASS");

        // Testcase2 (22-30 ns): valid=0 không ngăn chốt dữ liệu.
        // Mong đợi: valid_W=0, các đầu ra còn lại vẫn bằng đầu vào tương ứng.
        #1; // 22 ns
        test_case = 2;
        @(posedge clk);
        #1; // 26 ns: sau cạnh lên 25 ns.
        if (outputs_W !== inputs_M) $fatal(1, "Testcase2 FAIL");
        $display("Testcase2 PASS");

        // Testcase3 (30-36 ns): reset đồng bộ khi đang có dữ liệu.
        // Đầu vào: rst=1. Mong đợi: giữ dữ liệu trước cạnh lên, sau đó xóa về 0.
        @(negedge clk); // 30 ns
        test_case = 3;
        rst = 1;
        #1; // 31 ns: reset chưa có hiệu lực vì chưa có cạnh lên.
        if (outputs_W !== inputs_M) $fatal(1, "Testcase3 FAIL");
        @(posedge clk);
        #1; // 36 ns: sau cạnh lên 35 ns, toàn bộ đầu ra bằng 0.
        if (outputs_W !== 105'd0) $fatal(1, "Testcase3 FAIL");
        $display("Testcase3 PASS");

        $display("TOTAL: 3 PASSED, 0 FAILED");
        $finish;
    end
endmodule
