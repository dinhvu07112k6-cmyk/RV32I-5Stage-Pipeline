`timescale 1ns/1ps

// Kiểm thử độc lập MUX 2:1 32 bit (rtl/common/mux2_1.v).
// - sel = 0 chọn in0, sel = 1 chọn in1, mọi bit đi đúng vị trí.
// - 500 vector ngẫu nhiên.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_mux2_1_full (569 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 569, kết thúc ở 570 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            sel, in0, in1, out.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "sel=0 chon in0", "sel=1 chon in1"
//         -> đảo ngược hai ngõ vào.
//     "walking one/zero ..."
//         -> nối nhầm hoặc đảo vị trí một bit (so thực tế với mong đợi để thấy bit nào).
//     "in1 doi khi sel=0"
//         -> out bị ảnh hưởng bởi ngõ vào không được chọn.
module tb_mux2_1_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_mux2_1_full.vcd");
        $dumpvars(0, tb_mux2_1_full);
    end
`endif

    reg  [31:0] in0, in1;
    reg         sel;
    wire [31:0] out;

    mux2_1 dut (.in0(in0), .in1(in1), .sel(sel), .out(out));

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] pattern, inverted;   // biến 32 bit: tránh ~ bị mở rộng lên 256 bit khi truyền vào task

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
            if (fail_count == 0) $display("RESULT: PASS tb_mux2_1_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_mux2_1_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    initial begin
        // Giá trị cơ bản.
        in0 = 32'd100; in1 = 32'd250;
        sel = 1'b0; #1; check("sel=0 chon in0", out, 32'd100);
        sel = 1'b1; #1; check("sel=1 chon in1", out, 32'd250);

        // Mẫu bit xen kẽ: phát hiện dây bị đảo hoặc nối nhầm.
        in0 = 32'hAAAAAAAA; in1 = 32'h55555555;
        sel = 1'b0; #1; check("mau AAAA sel=0", out, 32'hAAAAAAAA);
        sel = 1'b1; #1; check("mau 5555 sel=1", out, 32'h55555555);

        // Đổi đầu vào không được chọn thì đầu ra không đổi.
        sel = 1'b0; in0 = 32'h12345678; in1 = 32'hFFFFFFFF; #1;
        in1 = 32'h00000000; #1;
        check("in1 doi khi sel=0", out, 32'h12345678);

        // Từng bit một (walking one) qua cả hai nhánh.
        for (i = 0; i < 32; i = i + 1) begin
            pattern = 32'd1 << i;
            inverted = ~pattern;
            in0 = pattern; in1 = inverted;
            sel = 1'b0; #1; check("walking one in0", out, pattern);
            sel = 1'b1; #1; check("walking zero in1", out, inverted);
        end

        // Ngẫu nhiên.
        for (i = 0; i < 500; i = i + 1) begin
            in0 = $random; in1 = $random; sel = $random;
            #1;
            check("ngau nhien", out, sel ? in1 : in0);
        end

        report;
    end

endmodule
