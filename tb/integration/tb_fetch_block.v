`timescale 1ns/1ps

// Khối IF: PC + MUX chọn PC + Instruction Memory + IF/ID. Testbench giả làm EX (redirect_E, target_E).
// Kiểm: IF/ID nhận đúng cặp (PC, lệnh) cùng chu kỳ; redirect đổi PC ở cạnh lên kế tiếp. Không có stall/flush.
// Sóng: simulation/vcd/tb_fetch_block.vcd (đọc ngay sau mỗi cạnh lên)
//   sau cạnh   pc_F   instr_F    pc_D   instr_D
//   25 ns      0x04   00a00113   0x00   00500093
//   35 ns      0x08   002081b3   0x04   00a00113
//   45 ns      0x40   00302023   0x08   002081b3   <- redirect_E = 1 từ 40 ns; lệnh 0x08 vẫn vào IF/ID (không flush)
//   55 ns      0x44   00000013   0x40   00302023
module tb_fetch_block;
    //==================== Tín hiệu ====================
    reg         clk = 0, rst = 1, redirect_E = 0;   // redirect_E = 1: EX yêu cầu nhảy
    reg  [31:0] target_E = 0;                       // địa chỉ đích khi nhảy
    wire [31:0] pc_F, instr_F;                      // tầng IF: PC hiện tại và lệnh đọc ở PC đó
    wire [31:0] pc_D, instr_D;                      // tầng ID: cặp (PC, lệnh) đã chốt trong IF/ID
    wire        valid_D;                            // 1: ID đang giữ lệnh thật, 0: ô trống

    //==================== Khối IF ====================
    // MUX chọn PC: nhảy thì target_E, không thì PC + 4.
    wire [31:0] pc_next = redirect_E ? target_E : pc_F + 32'd4;
    pc                 u_pc    (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem  (.addr(pc_F), .instr(instr_F));
    // IF/ID: không stall, không flush.
    pipe_if_id         u_if_id (.clk(clk), .rst(rst), .stall_D(1'b0), .flush_D(1'b0), .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
                                .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D));

    always #5 clk = ~clk;

    //==================== Kịch bản ====================
    initial begin
        $dumpfile("simulation/vcd/tb_fetch_block.vcd");
        $dumpvars(0, tb_fetch_block);
        // Chờ Instruction Memory khởi tạo NOP xong rồi mới nạp.
        #1;
        u_imem.memory[0]  = 32'h00500093;   // 0x00: addi x1, x0, 5
        u_imem.memory[1]  = 32'h00a00113;   // 0x04: addi x2, x0, 10
        u_imem.memory[2]  = 32'h002081b3;   // 0x08: add  x3, x1, x2
        u_imem.memory[16] = 32'h00302023;   // 0x40: sw   x3, 0(x0)  (ô 16 = địa chỉ 16 x 4)
        #19 rst = 0;                        // t = 20
        #20 redirect_E = 1; target_E = 32'h40;   // t = 40: nhảy tới 0x40
        #10 redirect_E = 0;
        #30 $finish;
    end
endmodule
