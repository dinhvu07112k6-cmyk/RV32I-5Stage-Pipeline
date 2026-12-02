`timescale 1ns/1ps

// Kiểm thử độc lập thanh ghi pipeline ID/EX (rtl/pipeline/pipe_id_ex.v).
// Gom 14 cổng thành vector 146 bit theo thứ tự trong docs/pipeline_interface.md:
// {valid, pc, rs1_value, rs2_value, imm, rd, alu_src, branch, jump,
//  mem_read, mem_write, reg_write, alu_ctrl, result_src}
// - Reset đồng bộ, giữ giữa chu kỳ, walking one, 300 chu kỳ ngẫu nhiên,
//   một lệnh ADDI/LW/SW/BEQ/JAL thật đi qua nguyên khối, reset giữa lúc chạy.
module tb_pipe_id_ex_full;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_pipe_id_ex_full.vcd");
        $dumpvars(0, tb_pipe_id_ex_full);
    end
`endif

    localparam W = 146;

    reg          clk, rst;
    reg  [W-1:0] in_vec;

    wire        valid_D, alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D;
    wire [31:0] pc_D, rs1_value_D, rs2_value_D, imm_D;
    wire [4:0]  rd_D;
    wire [3:0]  alu_ctrl_D;
    wire [1:0]  result_src_D;
    assign {valid_D, pc_D, rs1_value_D, rs2_value_D, imm_D, rd_D,
            alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D,
            alu_ctrl_D, result_src_D} = in_vec;

    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0]  rd_E;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E;
    wire [W-1:0] out_vec = {valid_E, pc_E, rs1_value_E, rs2_value_E, imm_E, rd_E,
                            alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E,
                            alu_ctrl_E, result_src_E};

    pipe_id_ex dut (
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
            if (fail_count == 0) $display("RESULT: PASS tb_pipe_id_ex_full (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_pipe_id_ex_full (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    function [W-1:0] random_vec(input dummy);
        random_vec = {$random, $random, $random, $random, $random};
    endfunction

    // Một lệnh đã giải mã: chốt qua một cạnh lên rồi so sánh từng trường.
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

        // 2. Lệnh thật đi qua nguyên khối (giá trị theo bảng control V1).
        //               valid pc       rs1        rs2        imm        rd    asrc br jp mr mw rw ctrl  rsrc
        pass_instr("ADDI x1,x0,5",
            {1'b1, 32'h10, 32'd0,      32'h1234,   32'd5,      5'd1,  1'b1,1'b0,1'b0,1'b0,1'b0,1'b1,4'd0,2'b00});
        pass_instr("LW x14,4(x0)",
            {1'b1, 32'h14, 32'd0,      32'd0,      32'd4,      5'd14, 1'b1,1'b0,1'b0,1'b1,1'b0,1'b1,4'd0,2'b01});
        pass_instr("SW x3,4(x0)",
            {1'b1, 32'h18, 32'd0,      32'd250,    32'd4,      5'd4,  1'b1,1'b0,1'b0,1'b0,1'b1,1'b0,4'd0,2'b00});
        pass_instr("BEQ x1,x2,-4",
            {1'b1, 32'h1C, 32'd7,      32'd7,      32'hFFFFFFFC,5'd29,1'b0,1'b1,1'b0,1'b0,1'b0,1'b0,4'd1,2'b00});
        pass_instr("JAL x1,+8",
            {1'b1, 32'h20, 32'd0,      32'd0,      32'd8,      5'd1,  1'b0,1'b0,1'b1,1'b0,1'b0,1'b1,4'd0,2'b10});
        pass_instr("o trong (bubble)", {W{1'b0}});

        // 3. Walking one qua toàn bộ 146 bit.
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
