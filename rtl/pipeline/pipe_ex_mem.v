module pipe_ex_mem (
    input         clk,
    input         rst,

    input         valid_E,
    input  [31:0] alu_result_E,
    input  [31:0] store_data_E,
    input  [31:0] pc_plus4_E,
    input  [4:0]  rd_E,
    input         mem_read_E,
    input         mem_write_E,
    input         reg_write_E,
    input  [1:0]  result_src_E,

    output reg        valid_M,
    output reg [31:0] alu_result_M,
    output reg [31:0] store_data_M,
    output reg [31:0] pc_plus4_M,
    output reg [4:0]  rd_M,
    output reg        mem_read_M,
    output reg        mem_write_M,
    output reg        reg_write_M,
    output reg [1:0]  result_src_M
);

    always @(posedge clk) begin
        if (rst) begin
            valid_M      <= 1'b0;
            alu_result_M <= 32'b0;
            store_data_M <= 32'b0;
            pc_plus4_M   <= 32'b0;
            rd_M         <= 5'b0;
            mem_read_M   <= 1'b0;
            mem_write_M  <= 1'b0;
            reg_write_M  <= 1'b0;
            result_src_M <= 2'b0;
        end else begin
            valid_M      <= valid_E;
            alu_result_M <= alu_result_E;
            store_data_M <= store_data_E;
            pc_plus4_M   <= pc_plus4_E;
            rd_M         <= rd_E;
            mem_read_M   <= mem_read_E;
            mem_write_M  <= mem_write_E;
            reg_write_M  <= reg_write_E;
            result_src_M <= result_src_E;
        end
    end

endmodule