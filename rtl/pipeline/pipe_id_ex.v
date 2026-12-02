// ID/EX captures operands and the control bits for the same instruction.
module pipe_id_ex (
    input wire clk, rst,
    input wire valid_D,
    input wire [31:0] pc_D, rs1_value_D, rs2_value_D, imm_D,
    input wire [4:0] rd_D,
    input wire alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D,
    input wire [3:0] alu_ctrl_D,
    input wire [1:0] result_src_D,

    output reg valid_E,
    output reg [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E,
    output reg [4:0] rd_E,
    output reg alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E,
    output reg [3:0] alu_ctrl_E,
    output reg [1:0] result_src_E
);
    always @(posedge clk) begin
        if (rst) begin
            valid_E <= 1'b0;
            pc_E <= 32'd0;
            rs1_value_E <= 32'd0;
            rs2_value_E <= 32'd0;
            imm_E <= 32'd0;
            rd_E <= 5'd0;
            alu_src_E <= 1'b0;
            branch_E <= 1'b0;
            jump_E <= 1'b0;
            mem_read_E <= 1'b0;
            mem_write_E <= 1'b0;
            reg_write_E <= 1'b0;
            alu_ctrl_E <= 4'd0;
            result_src_E <= 2'd0;
        end else begin
            valid_E <= valid_D;
            pc_E <= pc_D;
            rs1_value_E <= rs1_value_D;
            rs2_value_E <= rs2_value_D;
            imm_E <= imm_D;
            rd_E <= rd_D;
            alu_src_E <= alu_src_D;
            branch_E <= branch_D;
            jump_E <= jump_D;
            mem_read_E <= mem_read_D;
            mem_write_E <= mem_write_D;
            reg_write_E <= reg_write_D;
            alu_ctrl_E <= alu_ctrl_D;
            result_src_E <= result_src_D;
        end
    end
endmodule
