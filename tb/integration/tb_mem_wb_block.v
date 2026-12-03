`timescale 1ns/1ps

// Khối MEM + WB: EX/MEM + Data Memory + MEM/WB + pipeline_writeback + Register File.
// Testbench đóng vai EX, mỗi chu kỳ một lệnh. Xem: simulation/vcd/tb_mem_wb_block.vcd
// Lệnh vào EX/MEM ở cạnh lên thứ 1, MEM/WB ở cạnh thứ 2, ghi Register File ở cạnh thứ 3.
//
// Mong đợi (xem u_dmem.memory[...] và u_rf.registers[...]):
//   sw   RAM[4] = 0xAAAABBBB           -> memory[1] = 0xAAAABBBB
//   lw   x10 = RAM[4]                  -> x10 = 0xAAAABBBB
//   alu  x12 = 100                     -> x12 = 100
//   jal  x1 = pc + 4 = 0x44            -> x1 = 0x44
//   ghi  x0 = 99                       -> x0 vẫn = 0
//   ô trống mang sw RAM[8] và ghi x13  -> memory[2] = 0, x13 = 0
module tb_mem_wb_block;
    reg         clk = 0, rst = 1, valid_E = 0, mem_read_E = 0, mem_write_E = 0, reg_write_E = 0;
    reg  [31:0] alu_result_E = 0, store_data_E = 0, pc_plus4_E = 0;
    reg  [4:0]  rd_E = 0;
    reg  [1:0]  result_src_E = 0;
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M, valid_W, reg_write_W, wb_write_en;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W, write_data_W, unused1, unused2;
    wire [4:0]  rd_M, rd_W;
    wire [1:0]  result_src_M, result_src_W;

    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst), .valid_E(valid_E), .alu_result_E(alu_result_E),
        .store_data_E(store_data_E), .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M));
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M), .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M));
    pipe_mem_wb u_mem_wb (
        .clk(clk), .rst(rst), .valid_M(valid_M), .alu_result_M(alu_result_M),
        .mem_data_M(mem_data_M), .pc_plus4_M(pc_plus4_M), .rd_M(rd_M),
        .reg_write_M(reg_write_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .reg_write_W(reg_write_W), .result_src_W(result_src_W));
    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .write_data_W(write_data_W), .wb_write_en(wb_write_en));
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(5'd0), .rs2(5'd0),
        .rd(rd_W), .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(unused1), .read_data2(unused2));

    always #5 clk = ~clk;

    // Đưa một lệnh vào EX/MEM; ctrl = {mem_read, mem_write, reg_write}
    task ex(input v, input [31:0] alu, data, pc4, input [4:0] rd, input [2:0] ctrl, input [1:0] rsrc);
        #10 {valid_E, alu_result_E, store_data_E, pc_plus4_E, rd_E,
             mem_read_E, mem_write_E, reg_write_E, result_src_E} = {v, alu, data, pc4, rd, ctrl, rsrc};
    endtask

    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_mem_wb_block.vcd");
        $dumpvars(0, tb_mem_wb_block);
        for (i = 0; i < 4; i = i + 1)  $dumpvars(0, u_dmem.memory[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, u_rf.registers[i]);
        #20 rst = 0;
        //  v  alu  data           pc+4   rd  ctrl    rsrc
        ex(1, 4,   32'hAAAABBBB,  0,     0,  3'b010, 0);   // sw
        ex(1, 4,   0,             0,     10, 3'b101, 1);   // lw x10
        ex(1, 100, 0,             0,     12, 3'b001, 0);   // alu -> x12
        ex(1, 0,   0,             32'h44, 1, 3'b001, 2);   // jal x1
        ex(1, 99,  0,             0,     0,  3'b001, 0);   // ghi x0
        ex(0, 8,   32'h12345678,  0,     13, 3'b011, 0);   // ô trống
        ex(0, 0,   0,             0,     0,  3'b000, 0);
        #30 $finish;
    end
endmodule
