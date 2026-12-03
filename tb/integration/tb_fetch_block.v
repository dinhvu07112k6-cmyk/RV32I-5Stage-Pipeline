`timescale 1ns/1ps

// Khối IF: PC + MUX chọn PC tiếp theo + Instruction Memory + IF/ID (nối giống cpu_pipeline.v).
// Testbench đóng vai EX (tự đưa redirect_E, target_E). Xem: simulation/vcd/tb_fetch_block.vcd
//
// Mong đợi trên sóng:
//   - Khi reset: pc_F = 0, valid_D = 0.
//   - Sau reset: pc_F = 0x04, 0x08...; IF/ID nhận (pc, lệnh) của chu kỳ trước.
//   - redirect_E = 1 (target 0x40): chu kỳ sau pc_F = 0x40, nhưng lệnh 0x08 vẫn vào IF/ID (chưa có flush).
//   - Sau đó pc_F = 0x44, pc_D = 0x40, instr_D = 0x00302023.
module tb_fetch_block;
    reg         clk = 0, rst = 1, redirect_E = 0;
    reg  [31:0] target_E = 0;
    wire [31:0] pc_F, instr_F, pc_D, instr_D;
    wire        valid_D;

    wire [31:0] pc_next = redirect_E ? target_E : pc_F + 32'd4;
    pc                 u_pc    (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem  (.addr(pc_F), .instr(instr_F));
    pipe_if_id         u_if_id (.clk(clk), .rst(rst), .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
                                .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D));

    always #5 clk = ~clk;

    initial begin
        $dumpfile("simulation/vcd/tb_fetch_block.vcd");
        $dumpvars(0, tb_fetch_block);
        #1;
        u_imem.memory[0]  = 32'h00500093;   // 0x00: addi x1, x0, 5
        u_imem.memory[1]  = 32'h00a00113;   // 0x04: addi x2, x0, 10
        u_imem.memory[2]  = 32'h002081b3;   // 0x08: add  x3, x1, x2
        u_imem.memory[16] = 32'h00302023;   // 0x40: sw   x3, 0(x0)
        #19 rst = 0;                        // t = 20
        #20 redirect_E = 1; target_E = 32'h40;   // t = 40, lúc pc_F = 0x08
        #10 redirect_E = 0;
        #30 $finish;
    end
endmodule
