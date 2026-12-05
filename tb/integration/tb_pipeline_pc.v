`timescale 1ns/1ps

// Drive EX inputs to check the real EX-to-IF connection in cpu_pipeline.
module tb_pipeline_pc;
    reg clk = 0;
    reg rst = 1;
    always #5 clk = ~clk;

    reg ex_valid = 0;
    reg ex_branch = 0;
    reg ex_jump = 0;
    reg hold_pc = 0;
    reg [31:0] ex_pc = 0;
    reg [31:0] ex_imm = 0;
    reg [31:0] ex_rs1 = 0;
    reg [31:0] ex_rs2 = 0;
    wire [31:0] pc_F;
    integer checks = 0;

    cpu_pipeline dut (.clk(clk), .rst(rst), .pc_F(pc_F));

    task check_pc;
        input [31:0] expected;
        input [8*64-1:0] description;
        begin
            if (pc_F !== expected)
                $fatal(1, "%0s: expected PC=%h, got %h", description, expected, pc_F);
            checks = checks + 1;
            $display("PASS %0s PC=%h", description, pc_F);
        end
    endtask

    task check_next;
        input [31:0] expected;
        input [8*64-1:0] description;
        begin
            @(posedge clk);
            #1;
            check_pc(expected, description);
        end
    endtask

    initial begin
        // Keep the actual EX combinational logic and PC selector active.
        // Only replace the ID/EX payload to exercise specific branch cases.
        force dut.valid_E = ex_valid;
        force dut.branch_E = ex_branch;
        force dut.jump_E = ex_jump;
        force dut.pc_E = ex_pc;
        force dut.imm_E = ex_imm;
        force dut.rs1_value_E = ex_rs1;
        force dut.rs2_value_E = ex_rs2;
        force dut.rs1_E = 5'd0;
        force dut.rs2_E = 5'd0;
        force dut.stall_F = hold_pc;
        if ($test$plusargs("vcd")) begin
            $dumpfile("simulation/pipeline_pc.vcd");
            $dumpvars(0, tb_pipeline_pc);
        end

        check_next(0, "initial reset");
        @(negedge clk); rst = 0;
        check_next(4, "sequential fetch");
        check_next(8, "second sequential fetch");

        @(negedge clk); hold_pc = 1;
        check_next(8, "stall holds PC");
        check_next(8, "stall holds PC for another cycle");

        @(negedge clk);
        hold_pc = 0; ex_valid = 1; ex_branch = 1;
        ex_pc = 32'd100; ex_imm = 32'd16;
        ex_rs1 = 32'd7; ex_rs2 = 32'd7;
        #1;
        check_pc(8, "PC holds before rising edge");
        if (dut.pc_next !== 32'd116 || dut.redirect_E !== 1'b1)
            $fatal(1, "BEQ must use the instruction PC at EX plus immediate");
        check_next(116, "BEQ taken forward");

        @(negedge clk); ex_rs2 = 32'd8;
        check_next(120, "BEQ not taken");

        @(negedge clk);
        ex_rs2 = 32'd7; ex_pc = 32'd80; ex_imm = -32'd16;
        check_next(64, "BEQ taken backward");

        @(negedge clk);
        ex_branch = 0; ex_jump = 1;
        ex_pc = 32'd200; ex_imm = 32'd12;
        ex_rs1 = 32'd1; ex_rs2 = 32'd2;
        check_next(212, "JAL ignores operand equality");

        @(negedge clk);
        ex_pc = 32'd100; ex_imm = -32'd20;
        check_next(80, "JAL backward");

        @(negedge clk); hold_pc = 1;
        ex_pc = 32'd100; ex_imm = -32'd20;
        check_next(80, "redirect has priority over stall");

        @(negedge clk); hold_pc = 0; ex_valid = 0;
        #1;
        if (dut.redirect_E !== 1'b0) $fatal(1, "Invalid EX must not redirect");
        check_next(84, "invalid jump ignored");

        @(negedge clk);
        ex_jump = 0; ex_branch = 1; ex_rs2 = ex_rs1;
        check_next(88, "invalid branch ignored");

        @(negedge clk);
        ex_valid = 1; rst = 1;
        #1;
        check_pc(88, "synchronous reset waits for rising edge");
        check_next(0, "reset has priority over redirect");

        @(negedge clk);
        rst = 0; ex_branch = 0; ex_jump = 0;
        check_next(4, "sequential fetch after reset");
        $display("PASS tb_pipeline_pc: %0d PC checks", checks);
        $finish;
    end

    initial begin
        #1000;
        $fatal(1, "PC test timed out");
    end
endmodule
