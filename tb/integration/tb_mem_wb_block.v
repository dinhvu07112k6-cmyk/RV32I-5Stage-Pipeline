`timescale 1ns/1ps

// Kiểm thử tích hợp khối MEM + WB: EX/MEM + Data Memory (cổng chặn như cpu_pipeline)
// + MEM/WB + pipeline_writeback + Register File.
// Testbench đóng vai tầng EX, mỗi chu kỳ đưa một lệnh vào EX/MEM.
// - SW ghi đúng ô nhớ; LW đọc đúng dữ liệu (kể cả SW ngay trước LW cùng địa chỉ).
// - Kết quả ALU, dữ liệu LW, PC + 4 của JAL được ghi đúng thanh ghi.
// - Thứ tự và thời điểm ghi về: lệnh vào EX/MEM ở cạnh lên thứ n thì Register File
//   được ghi ở cạnh lên thứ n + 2 (EX/MEM -> MEM/WB -> Register File).
// - Ô trống, rd = x0, địa chỉ sai, reset: không ghi bộ nhớ và không ghi thanh ghi.
module tb_mem_wb_block;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_mem_wb_block.vcd");
        $dumpvars(0, tb_mem_wb_block);
    end
`endif

    reg         clk, rst;

    // Đầu vào EX/MEM do testbench cấp.
    reg         valid_E, mem_read_E, mem_write_E, reg_write_E;
    reg  [31:0] alu_result_E, store_data_E, pc_plus4_E;
    reg  [4:0]  rd_E;
    reg  [1:0]  result_src_E;

    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [4:0]  rd_M;
    wire [1:0]  result_src_M;
    wire        valid_W, reg_write_W;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W, write_data_W;
    wire [4:0]  rd_W;
    wire [1:0]  result_src_W;
    wire        wb_write_en;

    // Cổng đọc Register File do testbench dùng để kiểm tra.
    reg  [4:0]  rs1, rs2;
    wire [31:0] rd1, rd2;

    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
    );

    // MEM giống cpu_pipeline.v
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M),
        .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M)
    );

    pipe_mem_wb u_mem_wb (
        .clk(clk), .rst(rst), .valid_M(valid_M),
        .alu_result_M(alu_result_M), .mem_data_M(mem_data_M), .pc_plus4_M(pc_plus4_M),
        .rd_M(rd_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W)
    );

    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W),
        .mem_data_W(mem_data_W), .pc_plus4_W(pc_plus4_W),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1), .rs2(rs2), .rd(rd_W),
        .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(rd1), .read_data2(rd2)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer cycle, i;

    // Nhật ký ghi về: (chu kỳ, rd, dữ liệu) tại mỗi cạnh lên có wb_write_en = 1.
    integer    wb_n;
    integer    wb_cycle [0:63];
    reg [4:0]  wb_rd     [0:63];
    reg [31:0] wb_data   [0:63];
    integer    issue_cycle [0:63];
    integer    issue_n;

    always @(posedge clk) begin
        cycle <= cycle + 1;
        if (wb_write_en === 1'b1) begin
            wb_cycle[wb_n] = cycle; wb_rd[wb_n] = rd_W; wb_data[wb_n] = write_data_W;
            wb_n = wb_n + 1;
        end
    end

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
            if (fail_count == 0) $display("RESULT: PASS tb_mem_wb_block (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_mem_wb_block (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Đưa một lệnh vào EX/MEM ở cạnh lên kế tiếp.
    task issue(input v, input [31:0] alu, input [31:0] store, input [31:0] plus4, input [4:0] rd,
               input mr, input mw, input rw, input [1:0] rsrc);
        begin
            @(negedge clk);
            valid_E = v; alu_result_E = alu; store_data_E = store; pc_plus4_E = plus4; rd_E = rd;
            mem_read_E = mr; mem_write_E = mw; reg_write_E = rw; result_src_E = rsrc;
            issue_cycle[issue_n] = cycle; issue_n = issue_n + 1;
        end
    endtask

    task bubble;
        begin
            issue(0, 0, 0, 0, 0, 0, 0, 0, 2'b00);
        end
    endtask

    task read_reg(input [8*48-1:0] name, input [4:0] r, input [31:0] expected);
        begin
            rs1 = r; rs2 = r; #1;
            check(name, rd1, expected);
            check(name, rd2, expected);
        end
    endtask

    // Kiểm tra lần ghi thứ k: thanh ghi, dữ liệu và độ trễ so với lúc đưa lệnh.
    task check_wb(input integer k, input integer issue_idx, input [4:0] rd, input [31:0] data);
        begin
            check("thu tu ghi ve: rd", wb_rd[k], rd);
            check("thu tu ghi ve: du lieu", wb_data[k], data);
            check("ghi Register File sau dung 2 canh len", wb_cycle[k] - issue_cycle[issue_idx], 2);
        end
    endtask

    initial begin
        clk = 0; rst = 1; cycle = 0; wb_n = 0; issue_n = 0; rs1 = 0; rs2 = 0;
        valid_E = 1; mem_read_E = 0; mem_write_E = 1; reg_write_E = 1;
        alu_result_E = 32'h40; store_data_E = 32'hBAD0BAD0; pc_plus4_E = 0; rd_E = 5'd31;
        result_src_E = 2'b00;

        // Reset: lệnh SW/ghi thanh ghi đang đợi ở đầu vào không được thực hiện.
        repeat (4) @(posedge clk);
        #1;
        check("reset: khong ghi bo nho", u_dmem.memory[16], 32'd0);
        check("reset: khong ghi thanh ghi", wb_n, 0);
        // Thay lệnh đang đợi bằng ô trống rồi mới nhả reset (cùng cạnh xuống).
        @(negedge clk);
        valid_E = 0; mem_write_E = 0; reg_write_E = 0;
        rst = 0; cycle = 0;

        //     v  alu(địa chỉ)  store         pc+4   rd     mr mw rw rsrc
        issue(1, 32'h10,       32'hAAAA5555, 32'h04, 5'd0,  0, 1, 0, 2'b00); // 0: SW RAM[0x10]
        issue(1, 32'h14,       32'h12345678, 32'h08, 5'd0,  0, 1, 0, 2'b00); // 1: SW RAM[0x14]
        issue(1, 32'h10,       32'd0,        32'h0C, 5'd5,  1, 0, 1, 2'b01); // 2: LW x5 <- RAM[0x10]
        issue(1, 32'h18,       32'hCAFEF00D, 32'h10, 5'd0,  0, 1, 0, 2'b00); // 3: SW RAM[0x18]
        issue(1, 32'h18,       32'd0,        32'h14, 5'd6,  1, 0, 1, 2'b01); // 4: LW x6 ngay sau SW cùng địa chỉ
        issue(1, 32'h00000077, 32'd0,        32'h18, 5'd7,  0, 0, 1, 2'b00); // 5: ALU x7 = 0x77
        issue(1, 32'h00000000, 32'd0,        32'h44, 5'd1,  0, 0, 1, 2'b10); // 6: JAL x1 = 0x44
        issue(0, 32'h1C,       32'hDEADDEAD, 32'h20, 5'd8,  0, 1, 1, 2'b00); // 7: ô trống: không ghi gì
        issue(1, 32'h00000099, 32'd0,        32'h24, 5'd0,  0, 0, 1, 2'b00); // 8: rd = x0: bỏ qua
        issue(1, 32'h13,       32'd0,        32'h28, 5'd9,  1, 0, 1, 2'b01); // 9: LW lệch hàng: x9 = 0
        issue(1, 32'h400,      32'h0BADF00D, 32'h2C, 5'd0,  0, 1, 0, 2'b00); // 10: SW ngoài bộ nhớ: bỏ qua
        issue(1, 32'h14,       32'd0,        32'h30, 5'd10, 1, 0, 1, 2'b01); // 11: LW x10 <- RAM[0x14]
        issue(1, 32'h00000055, 32'd0,        32'h34, 5'd11, 0, 0, 1, 2'b11); // 12: result_src = 11: chặn ghi
        bubble; bubble; bubble; bubble;

        // Bộ nhớ dữ liệu.
        check("RAM[0x10]", u_dmem.memory[4], 32'hAAAA5555);
        check("RAM[0x14]", u_dmem.memory[5], 32'h12345678);
        check("RAM[0x18]", u_dmem.memory[6], 32'hCAFEF00D);
        check("o trong khong ghi RAM[0x1C]", u_dmem.memory[7], 32'd0);
        for (i = 8; i < 256; i = i + 1)
            check("cac o khac giu 0", u_dmem.memory[i], 32'd0);

        // Register File.
        read_reg("x5 = LW RAM[0x10]", 5'd5, 32'hAAAA5555);
        read_reg("x6 = LW sau SW",    5'd6, 32'hCAFEF00D);
        read_reg("x7 = ALU",          5'd7, 32'h00000077);
        read_reg("x1 = PC+4 cua JAL", 5'd1, 32'h00000044);
        read_reg("x8 khong bi ghi",   5'd8, 32'd0);
        read_reg("x0 = 0",            5'd0, 32'd0);
        read_reg("x9 = 0 (lech hang)", 5'd9, 32'd0);
        read_reg("x10 = LW RAM[0x14]", 5'd10, 32'h12345678);
        read_reg("x11 bi chan (ma 11)", 5'd11, 32'd0);

        // Nhật ký ghi về: đúng 6 lần, đúng thứ tự, đúng độ trễ.
        check("so lan ghi ve", wb_n, 6);
        check_wb(0, 2,  5'd5,  32'hAAAA5555);
        check_wb(1, 4,  5'd6,  32'hCAFEF00D);
        check_wb(2, 5,  5'd7,  32'h00000077);
        check_wb(3, 6,  5'd1,  32'h00000044);
        check_wb(4, 9,  5'd9,  32'd0);
        check_wb(5, 11, 5'd10, 32'h12345678);

        // Reset khi SW đang ở MEM: không được ghi.
        issue(1, 32'h20, 32'h77777777, 32'h0, 5'd0, 0, 1, 0, 2'b00);
        @(posedge clk); #1;              // SW vừa vào EX/MEM
        @(negedge clk); rst = 1;
        @(posedge clk); #1;
        check("reset khi SW o MEM: khong ghi", u_dmem.memory[8], 32'd0);

        report;
    end

endmodule
