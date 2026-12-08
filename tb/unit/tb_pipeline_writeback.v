`timescale 1ns/1ps

module tb_pipeline_writeback;
    reg rst = 0;
    reg valid_W = 1;
    reg reg_write_W = 1;
    reg [4:0] rd_W = 3;
    reg [1:0] result_src_W = 0;
    reg [1:0] test_case = 1;
    wire [31:0] write_data_W;
    wire wb_write_en;

    pipeline_writeback dut (
        .rst(rst), .valid_W(valid_W), .reg_write_W(reg_write_W),
        .rd_W(rd_W), .result_src_W(result_src_W),
        .alu_result_W(32'd25), .mem_data_W(32'd50), .pc_plus4_W(32'd4),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    // Khối tổ hợp không cần clock. Kiểm tra sau khi đổi đầu vào 1 ns.
    initial begin
        $dumpfile("simulation/pipeline_writeback.vcd");
        $dumpvars(0, tb_pipeline_writeback);

        // Testcase1 (0-15 ns): chọn đúng nguồn dữ liệu, cho phép ghi.
        // src=0 chọn ALU=25; src=1 chọn MEM=50; src=2 chọn PC+4=4.
        #1;
        if ({wb_write_en, write_data_W} !== {1'b1, 32'd25})
            $fatal(1, "Testcase1 FAIL");
        #4; // 5 ns
        result_src_W = 1;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b1, 32'd50})
            $fatal(1, "Testcase1 FAIL");
        #4; // 10 ns
        result_src_W = 2;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b1, 32'd4})
            $fatal(1, "Testcase1 FAIL");
        $display("Testcase1 PASS");

        // Testcase2 (15-20 ns): mã chọn 3 không hợp lệ.
        // Mong đợi: dữ liệu ra 0 và không cho phép ghi.
        #4; // 15 ns
        test_case = 2;
        result_src_W = 3;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b0, 32'd0})
            $fatal(1, "Testcase2 FAIL");
        $display("Testcase2 PASS");

        // Testcase3 (20-45 ns): kiểm tra từng điều kiện cho phép ghi.
        // Mỗi lần chỉ vô hiệu một điều kiện; nguồn ALU vẫn xuất dữ liệu 25.
        #4; // 20 ns: reset phải chặn ghi.
        test_case = 3;
        result_src_W = 0;
        rst = 1;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b0, 32'd25})
            $fatal(1, "Testcase3 FAIL");
        #4; // 25 ns: lệnh không hợp lệ phải chặn ghi.
        rst = 0;
        valid_W = 0;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b0, 32'd25})
            $fatal(1, "Testcase3 FAIL");
        #4; // 30 ns: không có yêu cầu ghi thì phải chặn ghi.
        valid_W = 1;
        reg_write_W = 0;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b0, 32'd25})
            $fatal(1, "Testcase3 FAIL");
        #4; // 35 ns: bảo vệ thanh ghi x0.
        reg_write_W = 1;
        rd_W = 0;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b0, 32'd25})
            $fatal(1, "Testcase3 FAIL");
        #4; // 40 ns: khôi phục đủ điều kiện, phải cho phép ghi trở lại.
        rd_W = 3;
        #1;
        if ({wb_write_en, write_data_W} !== {1'b1, 32'd25})
            $fatal(1, "Testcase3 FAIL");
        $display("Testcase3 PASS");

        #4; // 45 ns
        $display("TOTAL: 3 PASSED, 0 FAILED");
        $finish;
    end
endmodule
