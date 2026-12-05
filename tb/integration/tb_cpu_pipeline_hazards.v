`timescale 1ns/1ps

// Execute the unscheduled program through the real CPU, without force/release.
module tb_cpu_pipeline_hazards;
    reg clk = 0;
    reg rst = 1;
    reg monitor = 0;
    always #5 clk = ~clk;
    wire [31:0] pc_F;
    cpu_pipeline dut (.clk(clk), .rst(rst), .pc_F(pc_F));

    integer stalls = 0;
    integer redirects = 0;
    integer checks = 0;
    integer index;
    reg [31:0] expected_registers [0:31];
    reg [31:0] old_pc, old_pc_D, old_instr_D, expected_pc;
    reg old_stall, old_redirect, old_valid_E;

    task check_word;
        input [31:0] actual;
        input [31:0] expected;
        input [8*48-1:0] description;
        begin
            if (actual !== expected)
                $fatal(1, "%0s: expected %h, got %h", description, expected, actual);
            checks = checks + 1;
        end
    endtask

    // Observe control before the edge and pipeline state after nonblocking updates.
    always @(posedge clk) begin
        if (monitor && !rst) begin
            old_pc = pc_F;
            old_pc_D = dut.pc_D;
            old_instr_D = dut.instr_D;
            old_stall = dut.stall_F;
            old_redirect = dut.redirect_E;
            old_valid_E = dut.valid_E;
            if ((old_stall !== 1'b0 && old_stall !== 1'b1) ||
                (old_redirect !== 1'b0 && old_redirect !== 1'b1))
                $fatal(1, "Unknown pipeline control");
            expected_pc = old_redirect ? dut.target_E :
                          old_stall ? old_pc : old_pc + 32'd4;
            if (old_stall) stalls = stalls + 1;
            if (old_redirect) redirects = redirects + 1;
            #1;
            check_word(pc_F, expected_pc, "next PC");
            if (old_stall && !old_redirect) begin
                check_word(dut.pc_D, old_pc_D, "stall holds ID PC");
                check_word(dut.instr_D, old_instr_D, "stall holds ID instruction");
                check_word(dut.valid_E, 0, "stall inserts EX bubble");
            end
            if (old_redirect) begin
                check_word(dut.valid_D, 0, "redirect flushes IF/ID");
                check_word(dut.valid_E, 0, "redirect flushes ID/EX");
                check_word(dut.valid_M, old_valid_E, "redirect preserves EX instruction");
            end
        end
    end

    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("simulation/cpu_pipeline_hazards.vcd");
            $dumpvars(0, tb_cpu_pipeline_hazards);
        end
        #1;
        $readmemh("programs/cpu_pipeline_hazards.hex", dut.u_imem.memory, 0, 55);
        @(posedge clk); #2;
        check_word(pc_F, 0, "initial reset PC");
        @(negedge clk); rst = 0;

        // Interrupt the first real load-use stall with reset, then rerun from PC 0.
        wait (dut.stall_F === 1'b1);
        @(negedge clk); rst = 1;
        @(posedge clk); #2;
        check_word(pc_F, 0, "reset during stall PC");
        check_word({dut.valid_D, dut.valid_E, dut.valid_M, dut.valid_W}, 0,
                   "reset clears pipeline validity");
        check_word(dut.wb_write_en, 0, "reset blocks register write");
        check_word(dut.store_en, 0, "reset blocks store");
        for (index = 0; index < 32; index = index + 1)
            check_word(dut.u_rf.registers[index], 0, "reset clears register");
        @(negedge clk); rst = 0; monitor = 1;

        wait (dut.u_dmem.memory[63] === 32'd16);
        repeat (8) @(negedge clk);
        monitor = 0;

        expected_registers[0] = 0;
        expected_registers[1] = 7;
        expected_registers[2] = 14;
        expected_registers[3] = 7;
        expected_registers[4] = 6;
        expected_registers[5] = 11;
        expected_registers[6] = 9;
        expected_registers[7] = 1;
        expected_registers[8] = 14;
        expected_registers[9] = 7;
        expected_registers[10] = 3;
        expected_registers[11] = 11;
        expected_registers[12] = 1;
        expected_registers[13] = 32'hffffffff;
        expected_registers[14] = 1;
        expected_registers[15] = 11;
        expected_registers[16] = 18;
        expected_registers[17] = 18;
        expected_registers[18] = 12;
        expected_registers[19] = 7;
        expected_registers[20] = 0;
        expected_registers[21] = 0;
        expected_registers[22] = 140;
        expected_registers[23] = 141;
        expected_registers[24] = 4;
        expected_registers[25] = 6;
        expected_registers[26] = 8;
        expected_registers[27] = 10;
        expected_registers[28] = 5;
        expected_registers[29] = 184;
        expected_registers[30] = 7;
        expected_registers[31] = 16;
        for (index = 0; index < 32; index = index + 1) begin
            if (dut.u_rf.registers[index] !== expected_registers[index])
                $fatal(1, "x%0d: expected %h, got %h", index,
                       expected_registers[index], dut.u_rf.registers[index]);
            checks = checks + 1;
        end
        check_word(dut.u_dmem.memory[0], 11, "forwarded store data");
        check_word(dut.u_dmem.memory[1], 18, "load-use ALU result");
        check_word(dut.u_dmem.memory[2], 18, "load-use store data");
        check_word(dut.u_dmem.memory[3], 7, "forwarded store address");
        check_word(dut.u_dmem.memory[4], 0, "wrong-path stores suppressed");
        check_word(stalls, 3, "only real load-use dependencies stall");
        check_word(redirects, 6, "taken branches and jumps");
        $display("PASS tb_cpu_pipeline_hazards: %0d checks, %0d stalls, %0d redirects",
                 checks, stalls, redirects);
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "Hazard CPU test timed out");
    end
endmodule
