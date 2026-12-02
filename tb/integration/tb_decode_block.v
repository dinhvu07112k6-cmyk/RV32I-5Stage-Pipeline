`timescale 1ns/1ps

// Kiểm thử tích hợp khối ID: IF/ID + Control Unit + Register File + Imm Generator
// + chặn điều khiển theo valid + ID/EX. Nối giống hệt cpu_pipeline.v.
// Testbench đóng vai IF (valid_F, pc_F, instr_F) và WB (cổng ghi Register File).
// - 18 mã lệnh thật đi liên tiếp mỗi chu kỳ một lệnh; ID/EX phải chứa đúng PC,
//   giá trị rs1/rs2, immediate, rd và tín hiệu điều khiển của từng lệnh.
// - Ô trống (valid_F = 0) và lệnh không hỗ trợ: mọi tín hiệu điều khiển bằng 0.
// - Ghi WB và đọc ID cùng chu kỳ: ID/EX nhận giá trị cũ (lý do cần cách 3 lệnh).
module tb_decode_block;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_decode_block.vcd");
        $dumpvars(0, tb_decode_block);
    end
`endif

    reg         clk, rst;
    reg         valid_F;
    reg  [31:0] pc_F, instr_F;
    reg         wb_en;
    reg  [4:0]  wb_rd;
    reg  [31:0] wb_data;

    // IF/ID
    wire        valid_D;
    wire [31:0] pc_D, instr_D;
    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .valid_F(valid_F), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    // ID giống cpu_pipeline.v
    wire [4:0] rs1_D = instr_D[19:15];
    wire [4:0] rs2_D = instr_D[24:20];
    wire [4:0] rd_D  = instr_D[11:7];
    wire decoded_alu_src, decoded_branch, decoded_jump;
    wire decoded_mem_read, decoded_mem_write, decoded_reg_write;
    wire [3:0] decoded_alu_ctrl;
    wire [1:0] decoded_result_src;
    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(decoded_alu_src), .alu_ctrl(decoded_alu_ctrl),
        .branch(decoded_branch), .jump(decoded_jump),
        .mem_read(decoded_mem_read), .mem_write(decoded_mem_write),
        .reg_write(decoded_reg_write), .result_src(decoded_result_src)
    );
    wire alu_src_D    = valid_D && decoded_alu_src;
    wire branch_D     = valid_D && decoded_branch;
    wire jump_D       = valid_D && decoded_jump;
    wire mem_read_D   = valid_D && decoded_mem_read;
    wire mem_write_D  = valid_D && decoded_mem_write;
    wire reg_write_D  = valid_D && decoded_reg_write;
    wire [3:0] alu_ctrl_D   = valid_D ? decoded_alu_ctrl : 4'd0;
    wire [1:0] result_src_D = valid_D ? decoded_result_src : 2'd0;
    wire [31:0] rs1_value_D, rs2_value_D, imm_D;
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1_D), .rs2(rs2_D), .rd(wb_rd),
        .write_data(wb_data), .reg_write(wb_en),
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );
    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));

    // ID/EX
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
    // Điều khiển ở EX theo thứ tự bit của Control Unit:
    // reg_write, alu_src, alu_ctrl, mem_read, mem_write, result_src, branch, jump
    wire [11:0] ctrl_E = {reg_write_E, alu_src_E, alu_ctrl_E, mem_read_E, mem_write_E,
                          result_src_E, branch_E, jump_E};

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;
    reg [31:0] model [0:31];

    // Lệnh đang nằm ở IF/ID, chờ kiểm tra khi sang ID/EX.
    reg         have_prev;
    reg [8*48-1:0] p_name;
    reg         p_valid;
    reg [31:0]  p_pc, p_imm, p_rs1v, p_rs2v;
    reg [4:0]   p_rd;
    reg [11:0]  p_ctrl;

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
            if (fail_count == 0) $display("RESULT: PASS tb_decode_block (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_decode_block (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    task check_prev;
        begin
            if (have_prev) begin
                check({p_name, " valid_E"},    valid_E,     p_valid);
                check({p_name, " pc_E"},       pc_E,        p_pc);
                check({p_name, " rs1_value"},  rs1_value_E, p_rs1v);
                check({p_name, " rs2_value"},  rs2_value_E, p_rs2v);
                check({p_name, " imm_E"},      imm_E,       p_imm);
                check({p_name, " rd_E"},       rd_E,        p_rd);
                check({p_name, " dieu khien"}, ctrl_E,      p_ctrl);
            end
        end
    endtask

    // Đưa một lệnh vào IF; lệnh trước đó (đã ở ID) được kiểm tra tại ID/EX.
    // ctrl: giá trị mong đợi theo bảng Control Unit (đã chặn nếu valid = 0).
    task push(input [8*48-1:0] name, input v, input [31:0] pc, input [31:0] w,
              input [11:0] ctrl, input [31:0] imm);
        begin
            @(negedge clk);
            valid_F = v; pc_F = pc; instr_F = w;
            @(posedge clk); #1;
            check_prev;
            // Lệnh w vừa vào IF/ID; giá trị thanh ghi được đọc trong chu kỳ này.
            have_prev = 1; p_name = name; p_valid = v; p_pc = pc; p_imm = imm;
            p_rs1v = model[w[19:15]]; p_rs2v = model[w[24:20]]; p_rd = w[11:7];
            p_ctrl = v ? ctrl : 12'h000;
        end
    endtask

    task wb_write(input [4:0] r, input [31:0] d);
        begin
            @(negedge clk);
            wb_en = 1; wb_rd = r; wb_data = d;
            @(posedge clk); #1;
            check_prev; have_prev = 0;
            wb_en = 0;
            if (r != 0) model[r] = d;
        end
    endtask

    initial begin
        clk = 0; rst = 1; valid_F = 0; pc_F = 0; instr_F = 0;
        wb_en = 0; wb_rd = 0; wb_data = 0; have_prev = 0;
        for (i = 0; i < 32; i = i + 1) model[i] = 32'd0;

        // 1. Reset: ID/EX rỗng.
        @(posedge clk); @(posedge clk); #1;
        check("reset ID/EX", {valid_E, pc_E, rs1_value_E, rs2_value_E, imm_E, rd_E, ctrl_E}, 0);
        @(negedge clk); rst = 0;

        // 2. Nạp Register File qua cổng WB: x1 = 10, x2 = -3, các thanh ghi khác có mẫu riêng.
        for (i = 1; i < 32; i = i + 1)
            wb_write(i, 32'h01010101 * i);
        wb_write(1, 32'd10);
        wb_write(2, 32'hFFFFFFFD);

        // 3. 18 lệnh đi liên tiếp.          valid pc     mã lệnh       ctrl     imm
        push("ADDI x1,x0,10",   1, 32'h00, 32'h00a00093, 12'hC00, 32'd10);
        push("ADDI x2,x0,-3",   1, 32'h04, 32'hffd00113, 12'hC00, 32'hFFFFFFFD);
        push("ADD x3,x1,x2",    1, 32'h08, 32'h002081b3, 12'h800, 32'd0);
        push("SUB x4,x1,x2",    1, 32'h0C, 32'h40208233, 12'h840, 32'd0);
        push("AND x5,x1,x2",    1, 32'h10, 32'h0020f2b3, 12'h880, 32'd0);
        push("OR x6,x1,x2",     1, 32'h14, 32'h0020e333, 12'h8C0, 32'd0);
        push("XOR x7,x1,x2",    1, 32'h18, 32'h0020c3b3, 12'h900, 32'd0);
        push("SLT x8,x2,x1",    1, 32'h1C, 32'h00112433, 12'h940, 32'd0);
        push("SLL x9,x1,x8",    1, 32'h20, 32'h008094b3, 12'h980, 32'd0);
        push("SRL x10,x9,x8",   1, 32'h24, 32'h0084d533, 12'h9C0, 32'd0);
        push("ANDI x11,x2,15",  1, 32'h28, 32'h00f17593, 12'hC80, 32'd15);
        push("ORI x12,x11,-16", 1, 32'h2C, 32'hff05e613, 12'hCC0, 32'hFFFFFFF0);
        push("SLTI x13,x2,-2",  1, 32'h30, 32'hffe12693, 12'hD40, 32'hFFFFFFFE);
        push("SW x3,4(x0)",     1, 32'h34, 32'h00302223, 12'h410, 32'd4);
        push("LW x14,4(x0)",    1, 32'h38, 32'h00402703, 12'hC24, 32'd4);
        push("BEQ x14,x3,8",    1, 32'h3C, 32'h00370463, 12'h042, 32'd8);
        push("JAL x16,8",       1, 32'h40, 32'h0080086f, 12'h809, 32'd8);
        push("LUI khong ho tro", 1, 32'h44, 32'hfffff537, 12'h000, 32'd0);
        // 4. Ô trống mang mã lệnh ADD/SW/JAL: điều khiển phải bị chặn về 0.
        push("o trong mang ADD", 0, 32'h48, 32'h002081b3, 12'h800, 32'd0);
        push("o trong mang SW",  0, 32'h4C, 32'h00302223, 12'h410, 32'd4);
        push("o trong mang JAL", 0, 32'h50, 32'h0080086f, 12'h809, 32'd8);
        push("NOP",             1, 32'h54, 32'h00000013, 12'hC00, 32'd0);

        // 5. Ghi WB và đọc ID cùng chu kỳ.
        //    Lệnh ADDI x5, x20, 0 nằm ở ID đúng chu kỳ WB ghi x20 = 0x5A5A5A5A.
        @(negedge clk);
        valid_F = 1; pc_F = 32'h60; instr_F = 32'h000a0293;   // addi x5, x20, 0
        @(posedge clk); #1;
        check_prev; have_prev = 0;
        @(negedge clk);
        valid_F = 1; pc_F = 32'h64; instr_F = 32'h000a0293;   // cùng lệnh, chu kỳ sau
        wb_en = 1; wb_rd = 5'd20; wb_data = 32'h5A5A5A5A;
        @(posedge clk); #1;
        wb_en = 0;
        check("cung chu ky: ID/EX nhan x20 cu", rs1_value_E, model[20]);
        model[20] = 32'h5A5A5A5A;
        @(negedge clk); valid_F = 0;
        @(posedge clk); #1;
        check("chu ky sau: ID/EX nhan x20 moi", rs1_value_E, 32'h5A5A5A5A);

        // 6. Reset giữa lúc chạy: ID/EX rỗng, Register File bị xóa.
        @(negedge clk); rst = 1; valid_F = 1; instr_F = 32'h002081b3;
        @(posedge clk); #1;
        check("reset giua chung ID/EX", {valid_E, ctrl_E}, 0);
        @(negedge clk); rst = 0;
        for (i = 0; i < 32; i = i + 1) model[i] = 32'd0;
        @(posedge clk); @(posedge clk); #1;
        check("sau reset x1, x2 doc 0", {rs1_value_E, rs2_value_E}, 64'd0);

        report;
    end

endmodule
