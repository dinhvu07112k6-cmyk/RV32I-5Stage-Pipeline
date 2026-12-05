`timescale 1ns/1ps

// Kiểm thử độc lập Instruction Memory (rtl/common/instruction_memory.v).
// - Mặc định mọi ô chứa NOP (0x00000013).
// - Đọc tổ hợp đúng ô theo địa chỉ byte; truy cập không tuần tự.
// - Địa chỉ lệch hàng hoặc vượt dung lượng trả về NOP (cả với depth nhỏ).
// - Nạp chương trình pipeline bằng $readmemh như testbench hệ thống.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_instruction_memory_full (527 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 527, kết thúc ở 528 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            addr, instr, instr_small.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "mac dinh NOP"
//         -> ô chưa nạp không phải 0x00000013.
//     "doc du 256 o", "nhay toi ..."
//         -> đổi địa chỉ byte sang chỉ số ô sai (phải bỏ 2 bit thấp: addr[31:2]).
//     "lech hang ...", "vuot dung luong", "dia chi 0x..."
//         -> địa chỉ không hợp lệ không trả về NOP.
//     "depth=4 ..."
//         -> kiểm tra giới hạn dùng số cố định 256 thay vì tham số depth.
//     "readmemh ..."
//         -> file .hex không đọc được hoặc nạp lệch ô.
module tb_instruction_memory_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_instruction_memory_full.vcd");
        $dumpvars(0, tb_instruction_memory_full);
    end
`endif

    localparam [31:0] NOP = 32'h00000013;

    reg  [31:0] addr;
    wire [31:0] instr, instr_small;

    instruction_memory dut (.addr(addr), .instr(instr));
    instruction_memory #(.depth(4)) dut_small (.addr(addr), .instr(instr_small));

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;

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
            if (fail_count == 0) $display("RESULT: PASS tb_instruction_memory_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_instruction_memory_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    task read_at(input [8*48-1:0] name, input [31:0] a, input [31:0] expected);
        begin
            addr = a; #1;
            check(name, instr, expected);
        end
    endtask

    initial begin
        addr = 0;
        #1;

        // 1. Mặc định: 256 ô đều là NOP.
        for (i = 0; i < 256; i = i + 1)
            read_at("mac dinh NOP", i * 4, NOP);

        // 2. Ghi mẫu riêng cho từng ô, đọc lại toàn bộ (ô đầu, giữa, cuối).
        for (i = 0; i < 256; i = i + 1)
            dut.memory[i] = 32'hA0000000 | (i << 4) | 32'h3;
        for (i = 0; i < 256; i = i + 1)
            read_at("doc du 256 o", i * 4, 32'hA0000000 | (i << 4) | 32'h3);

        // 3. Truy cập không tuần tự (như sau lệnh rẽ nhánh).
        read_at("nhay toi o cuoi", 32'd1020, 32'hA0000FF3);
        read_at("nhay ve o 0",     32'd0,    32'hA0000003);
        read_at("nhay toi o 100",  32'd400,  32'hA0000643);

        // 4. Địa chỉ không hợp lệ trả về NOP.
        read_at("lech hang +1",       32'd1,          NOP);
        read_at("lech hang +2",       32'd2,          NOP);
        read_at("lech hang +3",       32'd403,        NOP);
        read_at("vuot dung luong",    32'd1024,       NOP);
        read_at("dia chi 0x80000000", 32'h80000000,   NOP);
        read_at("dia chi 0xFFFFFFFC", 32'hFFFFFFFC,   NOP);

        // 5. Tham số depth = 4: ô 3 hợp lệ, ô 4 trở đi là NOP.
        dut_small.memory[3] = 32'h00302023;
        addr = 32'd12; #1; check("depth=4 o cuoi", instr_small, 32'h00302023);
        addr = 32'd16; #1; check("depth=4 vuot", instr_small, NOP);

        // 6. Nạp chương trình pipeline bằng $readmemh (bỏ qua chú thích //).
        for (i = 0; i < 256; i = i + 1) dut.memory[i] = NOP;
        $readmemh("programs/pipeline/sum_1_to_n.hex", dut.memory);
        read_at("readmemh lenh 0", 32'h00, 32'h00100093); // addi x1, x0, 1
        read_at("readmemh lenh 1", 32'h04, 32'h00b00113); // addi x2, x0, 11
        read_at("readmemh halt",   32'h54, 32'h00000063); // beq x0, x0, 0
        read_at("ngoai chuong trinh la NOP", 32'h80, NOP);

        report;
    end

endmodule
