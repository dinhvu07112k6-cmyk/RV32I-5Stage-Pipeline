`timescale 1ns/1ps

// Kiểm thử độc lập Data Memory (rtl/common/data_memory.v).
// - Khởi tạo 0; ghi tại cạnh lên khi mem_write = 1; đọc tổ hợp khi mem_read = 1.
// - mem_read = 0 thì đầu ra bằng 0; mem_write = 0 thì giữ dữ liệu.
// - Địa chỉ lệch hàng hoặc vượt dung lượng: đọc ra 0, bỏ qua ghi.
// - Ghi rồi đọc ở chu kỳ kế tiếp (SW ngay trước LW trong pipeline) thấy dữ liệu mới.
// - 1000 thao tác ngẫu nhiên so với mảng tham chiếu.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_data_memory_full (2032 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 2032, kết thúc ở 11236 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            clk, mem_read, mem_write, addr, write_data, read_data.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "khoi tao bang 0"
//         -> RAM không khởi tạo 0.
//     "mem_read = 0 xuat 0"
//         -> read_data không bị chặn khi mem_read = 0.
//     "truoc canh len doc gia tri cu"
//         -> ghi không đồng bộ (dữ liệu đổi ngay, không chờ cạnh lên).
//     "sau canh len doc gia tri moi"
//         -> SW ngay trước LW không thấy dữ liệu mới.
//     "ghi o dau/ke/cuoi"
//         -> đổi địa chỉ byte sang chỉ số ô sai (addr[31:2]).
//     "ghi sai dia chi khong lam hong o hop le"
//         -> địa chỉ lệch hàng hoặc vượt dung lượng vẫn ghi vào một ô.
//     "ngau nhien doc", "sau chuoi ngau nhien"
//         -> sai khi đọc/ghi xen kẽ: đọc addr= trong dòng FAIL.
module tb_data_memory_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_data_memory_full.vcd");
        $dumpvars(0, tb_data_memory_full);
    end
`endif

    reg         clk, mem_read, mem_write;
    reg  [31:0] addr, write_data;
    wire [31:0] read_data;

    data_memory dut (
        .clk(clk), .addr(addr), .write_data(write_data),
        .mem_read(mem_read), .mem_write(mem_write), .read_data(read_data)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] model [0:255];
    reg [31:0] value;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: addr=%h thực tế=%0h, mong đợi=%0h",
                             $time, name, addr, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_data_memory_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_data_memory_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    task write_word(input [31:0] a, input [31:0] d);
        begin
            @(negedge clk);
            addr = a; write_data = d; mem_write = 1'b1; mem_read = 1'b0;
            @(negedge clk);
            mem_write = 1'b0;
            if (a[1:0] == 2'b00 && a[31:2] < 256) model[a[31:2]] = d;
        end
    endtask

    task read_word(input [8*48-1:0] name, input [31:0] a, input [31:0] expected);
        begin
            addr = a; mem_read = 1'b1; #1;
            check(name, read_data, expected);
        end
    endtask

    task check_all(input [8*48-1:0] name);
        integer k;
        begin
            for (k = 0; k < 256; k = k + 1)
                read_word(name, k * 4, model[k]);
        end
    endtask

    initial begin
        clk = 0; mem_read = 0; mem_write = 0; addr = 0; write_data = 0;
        for (i = 0; i < 256; i = i + 1) model[i] = 32'd0;
        #1;

        // 1. Khởi tạo bằng 0.
        check_all("khoi tao bang 0");

        // 2. Ô đầu, ô kế, ô cuối.
        write_word(0,    32'h12345678);
        write_word(4,    32'h89ABCDEF);
        write_word(1020, 32'hFFFFFFFF);
        check_all("ghi o dau/ke/cuoi");

        // 3. mem_read = 0 thì đầu ra bằng 0.
        addr = 0; mem_read = 1'b0; #1;
        check("mem_read = 0 xuat 0", read_data, 32'd0);

        // 4. mem_write = 0 qua cạnh lên thì giữ dữ liệu.
        @(negedge clk);
        addr = 0; write_data = 32'hDEADBEEF; mem_write = 1'b0;
        @(posedge clk); #1;
        read_word("mem_write = 0 giu du lieu", 0, 32'h12345678);

        // 5. Đọc và ghi cùng ô trong một chu kỳ: dữ liệu mới chỉ thấy sau cạnh lên.
        @(negedge clk);
        addr = 8; write_data = 32'hCAFEF00D; mem_write = 1'b1; mem_read = 1'b1; #1;
        check("truoc canh len doc gia tri cu", read_data, 32'd0);
        @(posedge clk); #1;
        check("sau canh len doc gia tri moi", read_data, 32'hCAFEF00D);
        @(negedge clk);
        mem_write = 1'b0; model[2] = 32'hCAFEF00D;

        // 6. Địa chỉ không hợp lệ: không ghi, đọc ra 0.
        write_word(1,            32'h11111111);
        write_word(2,            32'h22222222);
        write_word(3,            32'h33333333);
        write_word(1024,         32'h44444444);
        write_word(32'h80000000, 32'h55555555);
        write_word(32'hFFFFFFFC, 32'h66666666);
        read_word("doc lech hang +1",   1,            0);
        read_word("doc lech hang +2",   6,            0);
        read_word("doc vuot dung luong", 1024,        0);
        read_word("doc 0xFFFFFFFC",     32'hFFFFFFFC, 0);
        check_all("ghi sai dia chi khong lam hong o hop le");

        // 7. Ngẫu nhiên: ghi/đọc xen kẽ trên vùng 0..1023, kiểm tra mỗi chu kỳ.
        for (i = 0; i < 1000; i = i + 1) begin
            @(negedge clk);
            value = $random;
            addr = {22'd0, value[9:2], 2'b00};
            if (i % 16 == 0) addr[1:0] = 2'b10;          // đôi khi lệch hàng
            write_data = $random; mem_write = $random; mem_read = $random; #1;
            check("ngau nhien doc", read_data,
                  (mem_read && addr[1:0] == 2'b00) ? model[addr[9:2]] : 32'd0);
            @(posedge clk);
            if (mem_write && addr[1:0] == 2'b00) model[addr[9:2]] = write_data;
        end
        @(negedge clk);
        mem_write = 1'b0;
        check_all("sau chuoi ngau nhien");

        report;
    end

endmodule
