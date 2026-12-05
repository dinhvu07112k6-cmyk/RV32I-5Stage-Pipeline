`timescale 1ns/1ps

// Kiểm thử độc lập thanh ghi pipeline EX/MEM (rtl/pipeline/pipe_ex_mem.v).
// Vector 107 bit: {valid, alu_result, store_data, pc_plus4, rd,
//                  mem_read, mem_write, reg_write, result_src}
// - Reset đồng bộ, giữ giữa chu kỳ, walking one, lệnh SW/LW/JAL thật,
//   300 chu kỳ ngẫu nhiên, reset giữa lúc chạy.
//
// Đọc kết quả (ĐÚNG / SAI):
//   ĐÚNG: log có dòng "RESULT: PASS tb_pipe_ex_mem_full (716 kiểm tra)".
//     Sóng (chạy --vcd): fail_count luôn = 0, pass_count tăng dần tới 716, kết thúc ở 4146 ns.
//   Kéo vào: pass_count, fail_count (Decimal); check.name (ASCII: tên trường hợp đang kiểm);
//            check.actual, check.expected (Hex);
//            clk, rst, in_vec, out_vec.
//   SAI: log in "FAIL [t=...] <tên>: thực tế=..., mong đợi=..." (tối đa 30 dòng), cuối cùng
//     "RESULT: FAIL". Trên sóng, đặt marker tại t trong dòng FAIL (chỗ fail_count tăng),
//     đọc check.name và các tín hiệu vào/ra ngay tại đó. Tra theo tên trường hợp:
//     "chot tai canh len", "giu giua chu ky"
//         -> EX/MEM không chốt ở cạnh lên, hoặc đổi giữa chu kỳ.
//     "walking one"
//         -> nối nhầm một bit (107 bit): so thực tế với mong đợi để thấy bit nào.
//     "reset ...", "... chua co canh len"
//         -> reset không đồng bộ hoặc không xóa hết.
module tb_pipe_ex_mem_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pipe_ex_mem_full.vcd");
        $dumpvars(0, tb_pipe_ex_mem_full);
    end
`endif

    localparam W = 107;

    reg          clk, rst;
    reg  [W-1:0] in_vec;

    wire        valid_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E;
    wire [4:0]  rd_E;
    wire [1:0]  result_src_E;
    assign {valid_E, alu_result_E, store_data_E, pc_plus4_E, rd_E,
            mem_read_E, mem_write_E, reg_write_E, result_src_E} = in_vec;

    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M;
    wire [4:0]  rd_M;
    wire [1:0]  result_src_M;
    wire [W-1:0] out_vec = {valid_M, alu_result_M, store_data_M, pc_plus4_M, rd_M,
                            mem_read_M, mem_write_M, reg_write_M, result_src_M};

    pipe_ex_mem dut (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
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
            if (fail_count == 0) $display("RESULT: PASS tb_pipe_ex_mem_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pipe_ex_mem_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    function [W-1:0] random_vec(input dummy);
        random_vec = {$random, $random, $random, $random};
    endfunction

    task pass_instr(input [8*48-1:0] name, input [W-1:0] slot);
        begin
            @(negedge clk); in_vec = slot;
            @(posedge clk); #1;
            check(name, out_vec, slot);
        end
    endtask

    initial begin
        clk = 0; rst = 1; in_vec = {W{1'b1}}; one = 1;

        // 1. Reset đồng bộ.
        @(posedge clk); #1; check("reset: dau ra = 0", out_vec, 0);
        @(negedge clk); rst = 0; #1;
        check("nha reset chua co canh len", out_vec, 0);

        // 2. Lệnh thật.   valid alu_result  store_data  pc+4       rd     mr   mw   rw   rsrc
        pass_instr("SW: dia chi 0x64, du lieu 10",
            {1'b1, 32'h00000064, 32'd10,      32'h08,    5'd5,  1'b0,1'b1,1'b0,2'b00});
        pass_instr("LW x14 tu dia chi 4",
            {1'b1, 32'h00000004, 32'd0,       32'h0C,    5'd14, 1'b1,1'b0,1'b1,2'b01});
        pass_instr("JAL x1: pc+4 = 0x24",
            {1'b1, 32'h00000000, 32'd0,       32'h24,    5'd1,  1'b0,1'b0,1'b1,2'b10});
        pass_instr("o trong", {W{1'b0}});

        // 3. Walking one.
        for (i = 0; i < W; i = i + 1) begin
            @(negedge clk); in_vec = one << i;
            @(posedge clk); #1; check("walking one", out_vec, in_vec);
        end

        // 4. Ngẫu nhiên.
        for (i = 0; i < 300; i = i + 1) begin
            @(negedge clk);
            held = out_vec;
            in_vec = random_vec(0); #1;
            check("giu giua chu ky", out_vec, held);
            @(posedge clk); #1;
            check("chot tai canh len", out_vec, in_vec);
        end

        // 5. Reset giữa lúc chạy.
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
