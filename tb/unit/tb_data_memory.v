`timescale 1ns/1ps

module tb_data_memory;
    reg clk, mem_read, mem_write;
    reg [31:0] addr, write_data;
    wire [31:0] read_data;
    reg [1:0] test_case; // 0: khởi tạo; 1, 2, 3: ca đang chạy.

    data_memory dut (
        .clk(clk), .addr(addr), .write_data(write_data),
        .mem_read(mem_read), .mem_write(mem_write), .read_data(read_data)
    );

    // Clock 10 ns: cạnh lên tại 5, 15, 25,... ns.
    always #5 clk = ~clk;

    initial begin
        $dumpfile("simulation/data_memory.vcd");
        $dumpvars(0, tb_data_memory);
        clk = 0;
        addr = 0;
        write_data = 0;
        mem_read = 0;
        mem_write = 0;
        test_case = 0;

        // Testcase1 (10-30 ns): đọc/ghi địa chỉ hợp lệ, ghi tại cạnh lên.
        // Ghi 25 vào địa chỉ byte 4 (ô nhớ số 1).
        // Mong đợi: trước cạnh lên đọc 0; sau cạnh lên đọc 25.
        #10; // 10 ns: đặt đầu vào tại cạnh xuống, tránh tranh chấp với DUT.
        test_case = 1;
        addr = 4;
        write_data = 25;
        mem_read = 1;
        mem_write = 1;
        #4; // 14 ns: chưa tới cạnh lên 15 ns.
        if (read_data !== 32'd0) $fatal(1, "Testcase1 FAIL");
        @(posedge clk);
        #1; // 16 ns: đợi phép ghi nonblocking của DUT hoàn tất.
        if (read_data !== 32'd25) $fatal(1, "Testcase1 FAIL");
        @(negedge clk); // 20 ns: tắt ghi, chuyển sang đọc ô khác.
        mem_write = 0;
        addr = 0;
        #2; // 22 ns: đọc lại địa chỉ 4, không cần chờ cạnh lên 25 ns.
        addr = 4;
        #1;
        if (read_data !== 32'd25) $fatal(1, "Testcase1 FAIL");
        $display("Testcase1 PASS");

        // Testcase2 (30-50 ns): kiểm tra mem_write và mem_read.
        // mem_write=0: thử ghi 50 nhưng dữ liệu cũ phải vẫn bằng 25.
        // mem_read=0: đầu ra bằng 0; bật lại phải đọc được 25.
        #7; // 30 ns
        test_case = 2;
        write_data = 50;
        mem_write = 0;
        @(posedge clk);
        #1; // 36 ns: đã đi qua cạnh lên 35 ns nhưng không được ghi 50.
        if (read_data !== 32'd25) $fatal(1, "Testcase2 FAIL");
        #4; // 40 ns
        mem_read = 0;
        #1;
        if (read_data !== 32'd0) $fatal(1, "Testcase2 FAIL");
        #1; // 42 ns: bật lại đọc để chứng minh bộ nhớ không bị xóa.
        mem_read = 1;
        #1;
        if (read_data !== 32'd25) $fatal(1, "Testcase2 FAIL");
        $display("Testcase2 PASS");

        // Testcase3 (50-70 ns): đọc/ghi địa chỉ không hợp lệ.
        // Ghi 50 vào addr=5 (lệch hàng), ghi 75 vào addr=1024 (ngoài biên).
        // Mong đợi: mỗi địa chỉ sai đọc ra 0 sau cạnh ghi; addr=4 vẫn là 25.
        #7; // 50 ns: thử địa chỉ lệch hàng.
        test_case = 3;
        addr = 5;
        write_data = 50;
        mem_write = 1;
        @(posedge clk);
        #1; // 56 ns: địa chỉ lệch hàng phải đọc ra 0 sau cạnh ghi.
        if (read_data !== 32'd0) $fatal(1, "Testcase3 FAIL");
        @(negedge clk); // 60 ns: chuyển sang thử địa chỉ ngoài biên.
        addr = 1024;
        write_data = 75;
        @(posedge clk);
        #1; // 66 ns: địa chỉ ngoài biên phải đọc ra 0 sau cạnh ghi.
        if (read_data !== 32'd0) $fatal(1, "Testcase3 FAIL");
        #1; // 67 ns: tắt ghi, đọc lại địa chỉ hợp lệ một lần.
        mem_write = 0;
        addr = 4;
        #1; // 68 ns: dữ liệu cũ tại địa chỉ 4 phải còn bằng 25.
        if (read_data !== 32'd25) $fatal(1, "Testcase3 FAIL");
        $display("Testcase3 PASS");

        #2; // 70 ns: kết thúc khoảng TC03.
        $display("TOTAL: 3 PASSED, 0 FAILED");
        $finish;
    end
endmodule
