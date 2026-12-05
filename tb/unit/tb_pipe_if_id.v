`timescale 1ns/1ps

module tb_pipe_if_id;
    reg clk = 0;
    reg rst = 1;
    reg stall_D = 0;
    reg flush_D = 0;
    reg valid_F = 1;
    reg [31:0] pc_F = 32'h00000000;
    reg [31:0] instr_F = 32'h00500093; // addi x1, x0, 5

    wire valid_D;
    wire [31:0] pc_D, instr_D;

    pipe_if_id dut (
        .clk(clk), .rst(rst),
        .stall_D(stall_D), .flush_D(flush_D),
        .valid_F(valid_F), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    wire [64:0] outputs_D = {valid_D, pc_D, instr_D};
    wire [64:0] inputs_F = {valid_F, pc_F, instr_F};

    always #5 clk = ~clk;

    task check_outputs;
        input [64:0] expected;
        begin
            #1;
            if (outputs_D !== expected)
                $fatal(1, "IF/ID at %0t: got valid=%b pc=%h instr=%h, expected valid=%b pc=%h instr=%h",
                       $time, valid_D, pc_D, instr_D,
                       expected[64], expected[63:32], expected[31:0]);
        end
    endtask

    initial begin
        $dumpfile("simulation/tb_pipe_if_id.vcd");
        $dumpvars(0, tb_pipe_if_id);

        // Reset đồng bộ: đầu ra về 0 dù đầu vào khác 0.
        @(posedge clk);
        check_outputs(65'b0);

        // Nhả reset giữa chu kỳ: đầu ra giữ 0, tới cạnh lên mới chốt lệnh ở 0x00.
        @(negedge clk);
        rst = 0;
        check_outputs(65'b0);
        @(posedge clk);
        check_outputs(inputs_F);

        // Đổi đầu vào giữa chu kỳ: đầu ra giữ lệnh cũ tới cạnh lên kế tiếp.
        @(negedge clk);
        pc_F = 32'h00000004;
        instr_F = 32'h00a00113; // addi x2, x0, 10
        check_outputs({1'b1, 32'h00000000, 32'h00500093});
        @(posedge clk);
        check_outputs(inputs_F);

        // Ô trống vẫn chuyển PC và mã lệnh; tầng sau chặn bằng valid_D.
        @(negedge clk);
        valid_F = 0;
        pc_F = 32'h00000008;
        instr_F = 32'h002081b3; // add x3, x1, x2
        check_outputs({1'b1, 32'h00000004, 32'h00a00113});
        @(posedge clk);
        check_outputs(inputs_F);

        // Mọi bit của PC và mã lệnh đi đúng vị trí.
        @(negedge clk);
        valid_F = 1;
        pc_F = 32'haaaaaaaa;
        instr_F = 32'h55555555;
        @(posedge clk);
        check_outputs(inputs_F);
        @(negedge clk);
        pc_F = 32'h55555555;
        instr_F = 32'haaaaaaaa;
        @(posedge clk);
        check_outputs(inputs_F);

        // Stall giữ cả valid, PC và mã lệnh dù đầu vào đã đổi.
        @(negedge clk);
        stall_D = 1;
        pc_F = 32'h20; instr_F = 32'h00000013;
        @(posedge clk);
        check_outputs({1'b1, 32'h55555555, 32'haaaaaaaa});

        // Flush thắng stall, đưa lệnh sai luồng về ô trống.
        @(negedge clk); flush_D = 1;
        @(posedge clk); check_outputs(65'd0);
        @(negedge clk); flush_D = 0;
        @(posedge clk); check_outputs(65'd0);
        @(negedge clk); stall_D = 0;
        @(posedge clk); check_outputs(inputs_F);

        // Bật reset giữa chu kỳ: đầu ra giữ giá trị cũ, tới cạnh lên mới về 0.
        @(negedge clk);
        rst = 1;
        check_outputs(inputs_F);
        @(posedge clk);
        check_outputs(65'b0);

        $display("PASS: pipe_if_id");
        $finish;
    end
endmodule
