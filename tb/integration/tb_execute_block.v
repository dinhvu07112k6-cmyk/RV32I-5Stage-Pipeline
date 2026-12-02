`timescale 1ns/1ps

// Kiểm thử tích hợp khối EX: ID/EX + pipeline_execute + EX/MEM.
// Testbench đóng vai tầng ID (đưa lệnh đã giải mã vào ID/EX), mỗi chu kỳ một lệnh.
// - Trong chu kỳ lệnh ở EX: redirect_E và target_E đúng.
// - Chu kỳ sau: EX/MEM chứa đúng kết quả ALU, dữ liệu SW, PC + 4, rd và điều khiển
//   của chính lệnh đó (không lẫn với lệnh trước/sau).
// - Ô trống mang JAL không được rẽ và đi qua EX/MEM với valid = 0.
module tb_execute_block;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_execute_block.vcd");
        $dumpvars(0, tb_execute_block);
    end
`endif

    reg         clk, rst;

    // Đầu vào ID/EX do testbench cấp.
    reg         valid_D, alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D;
    reg  [31:0] pc_D, rs1_value_D, rs2_value_D, imm_D;
    reg  [4:0]  rd_D;
    reg  [3:0]  alu_ctrl_D;
    reg  [1:0]  result_src_D;

    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire        redirect_E;

    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M;
    wire [4:0]  rd_M;
    wire [1:0]  result_src_M;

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

    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    pipe_ex_mem u_ex_mem (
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

    // Hàng đợi 2 tầng: lệnh ở EX (e_*) và lệnh ở MEM (m_*).
    reg            e_have, m_have;
    reg [8*40-1:0] e_name, m_name;
    reg [31:0]     e_alu, e_target, m_alu, m_store, m_plus4;
    reg            e_redirect, m_valid;
    reg [4:0]      m_rd;
    reg [4:0]      m_ctrl;   // {mem_read, mem_write, reg_write, result_src}
    reg [31:0]     e_store, e_plus4;
    reg            e_valid;
    reg [4:0]      e_rd, e_ctrl;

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
            if (fail_count == 0) $display("RESULT: PASS tb_execute_block (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_execute_block (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Sau mỗi cạnh lên: kiểm tra lệnh ở EX (tổ hợp) và lệnh ở MEM (EX/MEM).
    task check_stages;
        begin
            if (e_have) begin
                check({e_name, " redirect_E"}, redirect_E, e_redirect);
                if (e_redirect) check({e_name, " target_E"}, target_E, e_target);
            end
            if (m_have) begin
                check({m_name, " valid_M"},      valid_M,      m_valid);
                check({m_name, " alu_result_M"}, alu_result_M, m_alu);
                check({m_name, " store_data_M"}, store_data_M, m_store);
                check({m_name, " pc_plus4_M"},   pc_plus4_M,   m_plus4);
                check({m_name, " rd_M"},         rd_M,         m_rd);
                check({m_name, " dieu khien M"},
                      {mem_read_M, mem_write_M, reg_write_M, result_src_M}, m_ctrl);
            end
        end
    endtask

    // Đưa một lệnh đã giải mã vào ID/EX cùng kết quả mong đợi.
    task issue(input [8*40-1:0] name, input v, input [31:0] pc, input [31:0] a, input [31:0] b,
               input [31:0] imm, input [4:0] rd, input asrc, input br, input jp,
               input mr, input mw, input rw, input [3:0] ctl, input [1:0] rsrc,
               input [31:0] exp_alu, input exp_redirect, input [31:0] exp_target);
        begin
            @(negedge clk);
            valid_D = v; pc_D = pc; rs1_value_D = a; rs2_value_D = b; imm_D = imm; rd_D = rd;
            alu_src_D = asrc; branch_D = br; jump_D = jp; mem_read_D = mr; mem_write_D = mw;
            reg_write_D = rw; alu_ctrl_D = ctl; result_src_D = rsrc;
            @(posedge clk); #1;
            // Lệnh ở EX cũ chuyển sang MEM; lệnh mới vào EX.
            m_have = e_have; m_name = e_name; m_valid = e_valid; m_alu = e_alu;
            m_store = e_store; m_plus4 = e_plus4; m_rd = e_rd; m_ctrl = e_ctrl;
            e_have = 1; e_name = name; e_valid = v; e_alu = exp_alu; e_store = b;
            e_plus4 = pc + 32'd4; e_rd = rd; e_ctrl = {mr, mw, rw, rsrc};
            e_redirect = exp_redirect; e_target = exp_target;
            check_stages;
        end
    endtask

    initial begin
        clk = 0; rst = 1; e_have = 0; m_have = 0;
        valid_D = 0; alu_src_D = 0; branch_D = 0; jump_D = 0; mem_read_D = 0; mem_write_D = 0;
        reg_write_D = 0; pc_D = 0; rs1_value_D = 0; rs2_value_D = 0; imm_D = 0; rd_D = 0;
        alu_ctrl_D = 0; result_src_D = 0;
        @(posedge clk); @(posedge clk); #1;
        check("reset EX/MEM rong", {valid_M, alu_result_M, store_data_M, pc_plus4_M, rd_M}, 0);
        check("reset khong re", redirect_E, 1'b0);
        @(negedge clk); rst = 0;

        //     tên              v  pc     rs1          rs2          imm          rd   as br jp mr mw rw ctl rsrc  alu kỳ vọng  rẽ target
        issue("ADD 10+20",      1, 32'h00, 32'd10,      32'd20,      32'd0,       5'd3, 0,0,0, 0,0,1, 0, 2'b00, 32'd30,      0, 0);
        issue("SUB 10-(-3)",    1, 32'h04, 32'd10,      32'hFFFFFFFD,32'd0,       5'd4, 0,0,0, 0,0,1, 1, 2'b00, 32'd13,      0, 0);
        issue("SLT -3<10",      1, 32'h08, 32'hFFFFFFFD,32'd10,      32'd0,       5'd8, 0,0,0, 0,0,1, 5, 2'b00, 32'd1,       0, 0);
        issue("SRL logic",      1, 32'h0C, 32'h80000000,32'd4,       32'd0,       5'd9, 0,0,0, 0,0,1, 7, 2'b00, 32'h08000000,0, 0);
        issue("ADDI 10+(-16)",  1, 32'h10, 32'd10,      32'd99,      32'hFFFFFFF0,5'd5, 1,0,0, 0,0,1, 0, 2'b00, 32'hFFFFFFFA,0, 0);
        issue("ORI",            1, 32'h14, 32'h0000000A,32'd0,       32'hFFFFFFF0,5'd6, 1,0,0, 0,0,1, 3, 2'b00, 32'hFFFFFFFA,0, 0);
        issue("SW 250 -> 0x104",1, 32'h18, 32'h100,     32'd250,     32'd4,       5'd4, 1,0,0, 0,1,0, 0, 2'b00, 32'h104,     0, 0);
        issue("LW tu 0x100-4",  1, 32'h1C, 32'h100,     32'd0,       32'hFFFFFFFC,5'd14,1,0,0, 1,0,1, 0, 2'b01, 32'hFC,      0, 0);
        issue("BEQ re +12",     1, 32'h20, 32'd7,       32'd7,       32'd12,      5'd12,0,1,0, 0,0,0, 1, 2'b00, 32'd0,       1, 32'h2C);
        issue("BEQ khong re",   1, 32'h24, 32'd7,       32'd8,       32'd12,      5'd12,0,1,0, 0,0,0, 1, 2'b00, 32'hFFFFFFFF,0, 32'h30);
        issue("JAL lui -0x24",  1, 32'h28, 32'd0,       32'd0,       32'hFFFFFFDC,5'd1, 0,0,1, 0,0,1, 0, 2'b10, 32'd0,       1, 32'h04);
        issue("o trong mang JAL",0,32'h2C, 32'd0,       32'd0,       32'd8,       5'd1, 0,0,1, 0,0,1, 0, 2'b10, 32'd0,       0, 32'h34);
        issue("BEQ x0,x0 (halt)",1,32'h30, 32'd0,       32'd0,       32'd0,       5'd0, 0,1,0, 0,0,0, 1, 2'b00, 32'd0,       1, 32'h30);
        // Hai ô trống cuối để đẩy các lệnh trước ra khỏi EX/MEM.
        issue("o trong 1",      0, 32'h00, 32'd0, 32'd0, 32'd0, 5'd0, 0,0,0, 0,0,0, 0, 2'b00, 32'd0, 0, 0);
        issue("o trong 2",      0, 32'h00, 32'd0, 32'd0, 32'd0, 5'd0, 0,0,0, 0,0,0, 0, 2'b00, 32'd0, 0, 0);

        // Reset giữa lúc chạy xóa cả ID/EX và EX/MEM.
        @(negedge clk);
        valid_D = 1; jump_D = 1; rst = 1;
        @(posedge clk); #1;
        check("reset giua chung: khong re", redirect_E, 1'b0);
        check("reset giua chung: EX/MEM rong", {valid_M, reg_write_M, mem_write_M}, 3'b000);

        report;
    end

endmodule
