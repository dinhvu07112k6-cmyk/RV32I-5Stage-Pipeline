`timescale 1ns/1ps

// Kiểm thử tích hợp GIỮA CÁC KHỐI: ID/EX -> EX -> EX/MEM -> MEM -> MEM/WB -> WB
// -> Register File, và vòng phản hồi WB -> Register File -> ID (đọc toán hạng).
// Nối giống hệt cpu_pipeline.v. Testbench đóng vai Control Unit/Imm Generator:
// đưa tín hiệu đã giải mã + chỉ số rs1/rs2 (Register File được đọc thật).
// Kiểm tra:
// - Kết quả cuối cùng trong Register File và Data Memory.
// - Thời điểm ghi về: lệnh vào ID/EX ở cạnh lên n thì Register File được ghi ở cạnh n + 3.
// - Lệnh đọc cách lệnh ghi 1, 2, 3 lệnh thấy giá trị CŨ; cách 4 lệnh thấy giá trị MỚI
//   (CPU chưa có forwarding: đây là căn cứ cho quy tắc chèn 3 NOP).
// - SW rồi LW ngay sau cùng địa chỉ đọc đúng dữ liệu mới.
module tb_back_end_link;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_back_end_link.vcd");
        $dumpvars(0, tb_back_end_link);
    end
`endif

    reg clk, rst;

    // ---------------- Tầng ID do testbench giải mã ----------------
    reg         valid_D, alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D;
    reg  [31:0] pc_D, imm_D;
    reg  [4:0]  rs1_D, rs2_D, rd_D;
    reg  [3:0]  alu_ctrl_D;
    reg  [1:0]  result_src_D;
    wire [31:0] rs1_value_D, rs2_value_D;

    wire [4:0]  rd_W;
    wire [31:0] write_data_W;
    wire        wb_write_en;
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1_D), .rs2(rs2_D), .rd(rd_W),
        .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );

    // ---------------- ID/EX ----------------
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(rd_D),
        .alu_src_D(alu_src_D), .branch_D(branch_D), .jump_D(jump_D),
        .mem_read_D(mem_read_D), .mem_write_D(mem_write_D), .reg_write_D(reg_write_D),
        .alu_ctrl_D(alu_ctrl_D), .result_src_D(result_src_D),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    // ---------------- EX ----------------
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire        redirect_E;
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    // ---------------- EX/MEM, MEM ----------------
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [4:0]  rd_M;
    wire [1:0]  result_src_M;
    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
    );
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M),
        .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M)
    );

    // ---------------- MEM/WB, WB ----------------
    wire        valid_W, reg_write_W;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W;
    wire [1:0]  result_src_W;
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

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer cycle, slot_n, wb_n;
    integer slot_cycle [0:63];
    integer wb_cycle   [0:63];
    reg [4:0]  wb_rd   [0:63];
    reg [31:0] wb_data [0:63];

    always @(posedge clk) begin
        if (wb_write_en === 1'b1) begin
            wb_cycle[wb_n] = cycle; wb_rd[wb_n] = rd_W; wb_data[wb_n] = write_data_W;
            wb_n = wb_n + 1;
        end
        cycle <= cycle + 1;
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
            if (fail_count == 0) $display("RESULT: PASS tb_back_end_link (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_back_end_link (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Đưa một lệnh đã giải mã vào ID (vào ID/EX ở cạnh lên kế tiếp).
    task slot(input v, input [31:0] pc, input [4:0] rs1, input [4:0] rs2, input [31:0] imm,
              input [4:0] rd, input asrc, input jp, input mr, input mw, input rw,
              input [3:0] ctl, input [1:0] rsrc);
        begin
            @(negedge clk);
            valid_D = v; pc_D = pc; rs1_D = rs1; rs2_D = rs2; imm_D = imm; rd_D = rd;
            alu_src_D = asrc; branch_D = 0; jump_D = jp; mem_read_D = mr; mem_write_D = mw;
            reg_write_D = rw; alu_ctrl_D = ctl; result_src_D = rsrc;
            slot_cycle[slot_n] = cycle; slot_n = slot_n + 1;
        end
    endtask

    // ADDI rd, rs1, imm
    task addi(input [31:0] pc, input [4:0] rd, input [4:0] rs1, input [31:0] imm);
        slot(1, pc, rs1, 5'd0, imm, rd, 1, 0, 0, 0, 1, 4'd0, 2'b00);
    endtask

    task bubble;
        slot(0, 32'd0, 5'd0, 5'd0, 32'd0, 5'd0, 0, 0, 0, 0, 0, 4'd0, 2'b00);
    endtask

    task read_reg(input [8*48-1:0] name, input [4:0] r, input [31:0] expected);
        check(name, u_rf.registers[r], expected);
    endtask

    initial begin
        clk = 0; rst = 1; cycle = 0; slot_n = 0; wb_n = 0;
        valid_D = 0; alu_src_D = 0; branch_D = 0; jump_D = 0; mem_read_D = 0; mem_write_D = 0;
        reg_write_D = 0; pc_D = 0; imm_D = 0; rs1_D = 0; rs2_D = 0; rd_D = 0;
        alu_ctrl_D = 0; result_src_D = 0;
        repeat (2) @(posedge clk);
        @(negedge clk); rst = 0; cycle = 0;

        // slot 0..4: một lệnh ghi x1 và bốn lệnh đọc x1 ở khoảng cách 1..4.
        addi(32'h00, 5'd1, 5'd0, 32'd5);     // 0: x1 = 5
        addi(32'h04, 5'd2, 5'd1, 32'd1);     // 1: cách 1 -> x2 = 0 + 1
        addi(32'h08, 5'd3, 5'd1, 32'd1);     // 2: cách 2 -> x3 = 0 + 1
        addi(32'h0C, 5'd4, 5'd1, 32'd1);     // 3: cách 3 -> x4 = 0 + 1
        addi(32'h10, 5'd5, 5'd1, 32'd1);     // 4: cách 4 -> x5 = 5 + 1
        bubble; bubble; bubble;              // 5..7
        // slot 8: SW x5 -> RAM[8]; slot 9: LW x6 <- RAM[8] ngay sau SW.
        slot(1, 32'h20, 5'd0, 5'd5, 32'd8, 5'd8, 1, 0, 0, 1, 0, 4'd0, 2'b00);   // 8: SW x5, 8(x0)
        slot(1, 32'h24, 5'd0, 5'd0, 32'd8, 5'd6, 1, 0, 1, 0, 1, 4'd0, 2'b01);   // 9: LW x6, 8(x0)
        bubble; bubble; bubble;              // 10..12
        // slot 13: ADD x7 = x6 + x5 (cách LW 4 lệnh).
        slot(1, 32'h34, 5'd6, 5'd5, 32'd0, 5'd7, 0, 0, 0, 0, 1, 4'd0, 2'b00);   // 13: ADD x7
        // slot 14: JAL x8 -> x8 = pc + 4 = 0x3C.
        slot(1, 32'h38, 5'd0, 5'd0, 32'd16, 5'd8, 0, 1, 0, 0, 1, 4'd0, 2'b10);  // 14: JAL x8
        // slot 15: ghi x0 bị bỏ qua.
        addi(32'h3C, 5'd0, 5'd0, 32'd123);   // 15
        // slot 16: ô trống mang lệnh ghi x9: không ghi.
        slot(0, 32'h40, 5'd0, 5'd0, 32'd99, 5'd9, 1, 0, 0, 0, 1, 4'd0, 2'b00);  // 16
        repeat (5) bubble;

        // Kết quả cuối.
        read_reg("x1 = 5", 5'd1, 32'd5);
        read_reg("x2 = 1 (doc x1 cu, cach 1)", 5'd2, 32'd1);
        read_reg("x3 = 1 (doc x1 cu, cach 2)", 5'd3, 32'd1);
        read_reg("x4 = 1 (doc x1 cu, cach 3)", 5'd4, 32'd1);
        read_reg("x5 = 6 (doc x1 moi, cach 4)", 5'd5, 32'd6);
        read_reg("x6 = 6 (LW ngay sau SW)", 5'd6, 32'd6);
        read_reg("x7 = 12", 5'd7, 32'd12);
        read_reg("x8 = 0x3C (JAL)", 5'd8, 32'h3C);
        read_reg("x9 khong bi ghi", 5'd9, 32'd0);
        read_reg("x0 = 0", 5'd0, 32'd0);
        check("RAM[8] = 6", u_dmem.memory[2], 32'd6);

        // Nhật ký ghi về: 8 lần (x1..x8; ghi x0 và ô trống bị chặn), đúng thứ tự,
        // mỗi lần ở cạnh lên thứ n + 3.
        check("so lan ghi ve", wb_n, 8);
        check("ghi 0: x1",  {wb_rd[0], wb_data[0]}, {5'd1, 32'd5});
        check("ghi 0: tre", wb_cycle[0] - slot_cycle[0], 3);
        check("ghi 1: x2",  {wb_rd[1], wb_data[1]}, {5'd2, 32'd1});
        check("ghi 1: tre", wb_cycle[1] - slot_cycle[1], 3);
        check("ghi 4: x5",  {wb_rd[4], wb_data[4]}, {5'd5, 32'd6});
        check("ghi 4: tre", wb_cycle[4] - slot_cycle[4], 3);
        check("ghi 5: x6 (LW)", {wb_rd[5], wb_data[5]}, {5'd6, 32'd6});
        check("ghi 5: tre", wb_cycle[5] - slot_cycle[9], 3);
        check("ghi 6: x7",  {wb_rd[6], wb_data[6]}, {5'd7, 32'd12});
        check("ghi 7: x8 (JAL)", {wb_rd[7], wb_data[7]}, {5'd8, 32'h3C});
        check("ghi 7: tre", wb_cycle[7] - slot_cycle[14], 3);
        report;
    end

endmodule
