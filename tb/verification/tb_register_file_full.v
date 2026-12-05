`timescale 1ns/1ps

// Kiểm thử độc lập Register File (rtl/common/register_file.v).
// - Reset xóa cả 32 thanh ghi, reset ưu tiên hơn ghi.
// - Ghi/đọc đủ x1..x31 trên cả hai cổng đọc; x0 luôn bằng 0.
// - Ghi chỉ có hiệu lực sau cạnh lên (không đọc xuyên giá trị đang ghi).
//   Đây là lý do pipeline cần cách 3 lệnh giữa lệnh ghi và lệnh đọc.
// - 1000 thao tác ngẫu nhiên so với mảng tham chiếu.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_register_file_full (2264 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 2264, kết thúc ở 10832 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            clk, rst, reg_write, rd, write_data, rs1, rs2, read_data1, read_data2.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "sau reset tat ca bang 0", "reset lan hai"
//         -> reset không xóa đủ 32 thanh ghi.
//     "ghi du x1..x31"
//         -> ghi nhầm thanh ghi (giải mã rd sai).
//     "x0 ..."
//         -> x0 ghi được hoặc đọc ra khác 0.
//     "reg_write = 0 giu gia tri"
//         -> vẫn ghi khi reg_write = 0.
//     "cung chu ky: ... thay gia tri cu"
//         -> đọc xuyên giá trị đang ghi (thiết kế này phải thấy giá trị cũ trước cạnh lên).
//     "sau canh len: ..."
//         -> ghi không có hiệu lực sau cạnh lên.
//     "ngau nhien cong 1/2"
//         -> lỗi chỉ ở một cổng đọc: nối rs1/rs2 hoặc read_data1/2 nhầm.
module tb_register_file_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_register_file_full.vcd");
        $dumpvars(0, tb_register_file_full);
    end
`endif

    reg         clk, rst, reg_write;
    reg  [4:0]  rs1, rs2, rd;
    reg  [31:0] write_data;
    wire [31:0] read_data1, read_data2;

    register_file dut (
        .clk(clk), .rst(rst), .rs1(rs1), .rs2(rs2), .rd(rd),
        .write_data(write_data), .reg_write(reg_write),
        .read_data1(read_data1), .read_data2(read_data2)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] model [0:31];

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 30)
                    $display("FAIL [t=%0t] %0s: rs1=%0d rs2=%0d thực tế=%0h, mong đợi=%0h",
                             $time, name, rs1, rs2, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_register_file_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_register_file_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Ghi một thanh ghi trong một chu kỳ (đặt tín hiệu ở cạnh xuống).
    task write_reg(input [4:0] r, input [31:0] d);
        begin
            @(negedge clk);
            rd = r; write_data = d; reg_write = 1'b1;
            @(negedge clk);
            reg_write = 1'b0;
            if (r != 0) model[r] = d;
        end
    endtask

    // Đọc toàn bộ thanh ghi qua cả hai cổng và so với mô hình.
    task check_all(input [8*48-1:0] name);
        integer r;
        begin
            for (r = 0; r < 32; r = r + 1) begin
                rs1 = r; rs2 = 31 - r; #1;
                check(name, read_data1, model[r]);
                check(name, read_data2, model[31 - r]);
            end
        end
    endtask

    initial begin
        clk = 0; rst = 1; reg_write = 1'b1; rd = 5'd5; write_data = 32'hFFFFFFFF;
        rs1 = 0; rs2 = 0;
        for (i = 0; i < 32; i = i + 1) model[i] = 32'd0;

        // 1. Reset ưu tiên hơn ghi: x5 không được ghi khi rst = 1.
        @(posedge clk); @(negedge clk);
        reg_write = 1'b0; rst = 1'b0;
        check_all("sau reset tat ca bang 0");

        // 2. Ghi x1..x31 với mẫu riêng, đọc lại trên cả hai cổng.
        for (i = 1; i < 32; i = i + 1)
            write_reg(i, (i * 32'h01010101) ^ 32'hA5A5A5A5);
        check_all("ghi du x1..x31");

        // 3. x0 không ghi được.
        write_reg(5'd0, 32'hDEADBEEF);
        rs1 = 0; rs2 = 0; #1;
        check("x0 cong 1", read_data1, 32'd0);
        check("x0 cong 2", read_data2, 32'd0);
        // Kiểm tra cả ô nhớ bên trong: x0 không được giữ giá trị khác 0.
        check("x0 ben trong van = 0", dut.registers[0], 32'd0);

        // 4. reg_write = 0 thì không ghi.
        @(negedge clk);
        rd = 5'd7; write_data = 32'h11111111; reg_write = 1'b0;
        @(negedge clk);
        rs1 = 7; #1;
        check("reg_write = 0 giu gia tri", read_data1, model[7]);

        // 5. Ghi và đọc cùng thanh ghi trong một chu kỳ:
        //    trước cạnh lên đọc giá trị cũ, sau cạnh lên đọc giá trị mới.
        @(negedge clk);
        rd = 5'd9; write_data = 32'hCAFEF00D; reg_write = 1'b1;
        rs1 = 5'd9; rs2 = 5'd9; #1;
        check("cung chu ky: cong 1 thay gia tri cu", read_data1, model[9]);
        check("cung chu ky: cong 2 thay gia tri cu", read_data2, model[9]);
        @(posedge clk); #1;
        reg_write = 1'b0; model[9] = 32'hCAFEF00D;
        check("sau canh len: gia tri moi", read_data1, 32'hCAFEF00D);
        check("sau canh len: cong 2", read_data2, 32'hCAFEF00D);

        // 6. Ngẫu nhiên: mỗi chu kỳ một lần ghi (có thể tắt) và hai lần đọc.
        for (i = 0; i < 1000; i = i + 1) begin
            @(negedge clk);
            rd = $random; write_data = $random; reg_write = $random;
            rs1 = $random; rs2 = $random; #1;
            check("ngau nhien cong 1", read_data1, model[rs1]);
            check("ngau nhien cong 2", read_data2, model[rs2]);
            @(posedge clk);
            if (reg_write && rd != 0) model[rd] = write_data;
        end
        @(negedge clk);
        reg_write = 1'b0;
        check_all("sau chuoi ngau nhien");

        // 7. Reset giữa lúc chạy xóa lại toàn bộ.
        @(negedge clk);
        rst = 1'b1;
        @(negedge clk);
        rst = 1'b0;
        for (i = 0; i < 32; i = i + 1) model[i] = 32'd0;
        check_all("reset lan hai");

        report;
    end

endmodule
