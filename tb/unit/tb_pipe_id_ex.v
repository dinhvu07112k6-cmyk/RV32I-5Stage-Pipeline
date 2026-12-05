`timescale 1ns/1ps
module tb_pipe_id_ex;
    reg clk = 0;
    reg rst = 1;
    reg flush_E = 0;
    reg [4:0] rs1_D = 0, rs2_D = 0;
    wire [4:0] rs1_E, rs2_E;
    always #5 clk = ~clk;
    wire valid_D;
    wire [31:0] pc_D;
    wire [31:0] rs1_value_D;
    wire [31:0] rs2_value_D;
    wire [31:0] imm_D;
    wire [4:0] rd_D;
    wire alu_src_D;
    wire branch_D;
    wire jump_D;
    wire mem_read_D;
    wire mem_write_D;
    wire reg_write_D;
    wire [3:0] alu_ctrl_D;
    wire [1:0] result_src_D;
    wire valid_E;
    wire [31:0] pc_E;
    wire [31:0] rs1_value_E;
    wire [31:0] rs2_value_E;
    wire [31:0] imm_E;
    wire [4:0] rd_E;
    wire alu_src_E;
    wire branch_E;
    wire jump_E;
    wire mem_read_E;
    wire mem_write_E;
    wire reg_write_E;
    wire [3:0] alu_ctrl_E;
    wire [1:0] result_src_E;
    reg [145:0] decode_slot;
    wire [145:0] execute_slot = {valid_E, pc_E, rs1_value_E, rs2_value_E, imm_E, rd_E,
         alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, alu_ctrl_E, result_src_E};
    assign {valid_D, pc_D, rs1_value_D, rs2_value_D, imm_D, rd_D,
         alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D, alu_ctrl_D, result_src_D} = decode_slot;

    pipe_id_ex dut (
        .clk(clk), .rst(rst),
        .flush_E(flush_E),
        .rs1_D(rs1_D), .rs2_D(rs2_D), .rs1_E(rs1_E), .rs2_E(rs2_E),
        .valid_D(valid_D),
        .pc_D(pc_D),
        .rs1_value_D(rs1_value_D),
        .rs2_value_D(rs2_value_D),
        .imm_D(imm_D),
        .rd_D(rd_D),
        .alu_src_D(alu_src_D),
        .branch_D(branch_D),
        .jump_D(jump_D),
        .mem_read_D(mem_read_D),
        .mem_write_D(mem_write_D),
        .reg_write_D(reg_write_D),
        .alu_ctrl_D(alu_ctrl_D),
        .result_src_D(result_src_D),
        .valid_E(valid_E),
        .pc_E(pc_E),
        .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E),
        .imm_E(imm_E),
        .rd_E(rd_E),
        .alu_src_E(alu_src_E),
        .branch_E(branch_E),
        .jump_E(jump_E),
        .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E),
        .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E),
        .result_src_E(result_src_E)
    );

    initial begin
        decode_slot = '1;
        @(posedge clk); #1;
        if (execute_slot !== '0) $fatal(1, "ID/EX reset");
        @(negedge clk); rst = 0;
        rs1_D = 5'd3; rs2_D = 5'd7;
        decode_slot = {1'b1, 32'h10, 32'd0, 32'h12345678, 32'd5, 5'd1,
                       1'b1, 1'b0, 1'b0, 1'b0, 1'b0, 1'b1, 4'd0, 2'b00};
        #1;
        if (execute_slot !== '0) $fatal(1, "Changed without posedge");
        @(posedge clk); #1;
        if (execute_slot !== decode_slot) $fatal(1, "ADDI slot did not travel together");
        if (rs1_E !== 5'd3 || rs2_E !== 5'd7) $fatal(1, "Source indices did not travel with data");
        @(negedge clk);
        decode_slot = ~decode_slot;
        @(posedge clk); #1;
        if (execute_slot !== decode_slot || valid_E !== 1'b0)
            $fatal(1, "Back-to-back capture / invalid slot");
        @(negedge clk); flush_E = 1;
        #1;
        if (execute_slot !== decode_slot) $fatal(1, "Flush changed state before edge");
        @(posedge clk); #1;
        if (execute_slot !== '0 || rs1_E !== 0 || rs2_E !== 0)
            $fatal(1, "Flush must clear the complete ID/EX payload");
        @(negedge clk); flush_E = 0;
        @(posedge clk); #1;
        if (execute_slot !== decode_slot || rs1_E !== rs1_D || rs2_E !== rs2_D)
            $fatal(1, "Capture after flush");
        $display("PASS tb_pipe_id_ex");
        $finish;
    end
endmodule
