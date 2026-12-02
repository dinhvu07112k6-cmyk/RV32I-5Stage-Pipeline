module tb_pipe_ex_mem;
    reg         clk, rst;
    reg         valid_E, mem_read_E, mem_write_E, reg_write_E;
    reg  [1:0]  result_src_E;
    reg  [4:0]  rd_E;
    reg  [31:0] alu_result_E, store_data_E, pc_plus4_E;

    wire        valid_M, mem_read_M, mem_write_M, reg_write_M;
    wire [1:0]  result_src_M;
    wire [4:0]  rd_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M;

    pipe_ex_mem uut (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("pipe_ex_mem_wave.vcd");
        $dumpvars(0, tb_pipe_ex_mem);

        clk = 0; rst = 1; #10;
        rst = 0;
        valid_E = 1; alu_result_E = 32'h0000_0064; store_data_E = 32'h0000_000A;
        pc_plus4_E = 32'h0000_0008; rd_E = 5'd5;
        mem_read_E = 0; mem_write_E = 1; reg_write_E = 0; result_src_E = 2'b00; #10;

        #10;
        $finish;
    end
endmodule