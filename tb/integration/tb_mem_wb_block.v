`timescale 1ns/1ps

// Khối MEM + WB: EX/MEM + Data Memory + MEM/WB + pipeline_writeback + Register File.
// Mục tiêu: chứng minh ba nguồn ghi về (ALU, LW, PC + 4) đi đúng đường từ EX/MEM qua RAM, MEM/WB
//   tới Register File; ô trống không ghi RAM, không ghi thanh ghi; x0 luôn bằng 0. Bắt lỗi
//   result_src chọn nhầm nguồn, dữ liệu LW lệch 1 chu kỳ so với rd.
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
//
// Sóng ĐÚNG (kéo valid_M, alu_result_M, mem_write_M, mem_data_M, valid_W, rd_W, result_src_W,
// write_data_W, wb_write_en, u_dmem.memory[1..2], u_rf.registers[0, 1, 10, 12, 13]):
//   sau cạnh   ở WB                                         kết quả xuất hiện
//   45 ns      (sw đang ghi RAM ở cạnh này)                 memory[1] = 0xAAAABBBB
//   55 ns      lw:  rd_W = 10, write_data_W = 0xAAAABBBB    (ghi ở cạnh 65 ns)
//   65 ns      alu: rd_W = 12, write_data_W = 0x64          x10 = 0xAAAABBBB
//   75 ns      jal: rd_W = 1,  write_data_W = 0x44          x12 = 0x64
//   85 ns      x0:  rd_W = 0,  wb_write_en = 0              x1 = 0x44
//   95 ns      ô trống: rd_W = 13, wb_write_en = 0          x0, x13, memory[2] vẫn = 0
//   Quy tắc: thanh ghi chỉ đổi ở cạnh lên ngay sau lúc wb_write_en = 1, và nhận đúng write_data_W.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - memory[1] không đổi                        -> mem_write không tới RAM (chặn sai theo valid/rst).
//   - x10 = 4 (địa chỉ) thay vì 0xAAAABBBB        -> result_src chọn nhầm kết quả ALU cho LW.
//   - x10 nhận giá trị của lệnh trước/sau         -> dữ liệu LW lệch 1 chu kỳ so với rd_W.
//   - x1 = 0 thay vì 0x44                         -> nhánh result_src = 10 (PC + 4) không được nối.
//   - x0 khác 0, hoặc wb_write_en = 1 ở 85 ns     -> không chặn ghi x0.
//   - memory[2] hoặc x13 khác 0                   -> ô trống vẫn được ghi (quên valid).
module tb_mem_wb_block;
    //==================== Tín hiệu ====================
    // reg _E: testbench giả làm tầng EX, đưa kết quả đã tính sẵn vào EX/MEM.
    reg         clk = 0, rst = 1, valid_E = 0, mem_read_E = 0, mem_write_E = 0, reg_write_E = 0;
    reg  [31:0] alu_result_E = 0, store_data_E = 0, pc_plus4_E = 0;
    reg  [4:0]  rd_E = 0;
    reg  [1:0]  result_src_E = 0;
    // wire _M: lệnh ở MEM; wire _W: lệnh ở WB. wb_write_en = 1 thì Register File ghi ở cạnh lên.
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M, valid_W, reg_write_W, wb_write_en;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W, write_data_W, unused1, unused2;   // unused: cổng đọc không dùng
    wire [4:0]  rd_M, rd_W;
    wire [1:0]  result_src_M, result_src_W;

    //==================== Khối MEM + WB ====================
    // EX/MEM: chốt kết quả EX ở cạnh lên.
    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst), .valid_E(valid_E), .alu_result_E(alu_result_E),
        .store_data_E(store_data_E), .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M));
    // Data Memory: địa chỉ là alu_result_M. Chỉ đọc/ghi khi không reset và lệnh hợp lệ
    // (giống cpu_pipeline.v), nên ô trống không ghi được RAM.
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M), .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M));
    // MEM/WB: chốt kết quả ALU, dữ liệu đọc từ RAM và PC + 4 cùng với rd.
    pipe_mem_wb u_mem_wb (
        .clk(clk), .rst(rst), .valid_M(valid_M), .alu_result_M(alu_result_M),
        .mem_data_M(mem_data_M), .pc_plus4_M(pc_plus4_M), .rd_M(rd_M),
        .reg_write_M(reg_write_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .reg_write_W(reg_write_W), .result_src_W(result_src_W));
    // WB: result_src_W chọn giá trị ghi về (00 ALU, 01 LW, 10 PC + 4);
    // wb_write_en = 0 khi ô trống hoặc rd = x0.
    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .write_data_W(write_data_W), .wb_write_en(wb_write_en));
    // Register File: chỉ dùng cổng ghi; xem kết quả ở u_rf.registers[...].
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(5'd0), .rs2(5'd0),
        .rd(rd_W), .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(unused1), .read_data2(unused2));

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Task giả làm tầng EX ====================
    // Mỗi lần gọi: chờ 10 ns (1 chu kỳ) rồi đưa một lệnh vào đầu vào EX/MEM.
    // Tham số:  v    = valid_E (0: ô trống)    alu  = kết quả ALU (với SW/LW là địa chỉ)
    //           data = dữ liệu SW cần ghi      pc4  = PC + 4 (cho JAL)    rd = thanh ghi đích
    //           ctrl = {mem_read, mem_write, reg_write}
    //           rsrc = result_src (0 ALU, 1 dữ liệu LW, 2 PC + 4)
    task ex(input v, input [31:0] alu, data, pc4, input [4:0] rd, input [2:0] ctrl, input [1:0] rsrc);
        #10 {valid_E, alu_result_E, store_data_E, pc_plus4_E, rd_E,
             mem_read_E, mem_write_E, reg_write_E, result_src_E} = {v, alu, data, pc4, rd, ctrl, rsrc};
    endtask

    //==================== Kịch bản ====================
    // Mỗi lệnh: vào EX/MEM ở cạnh lên thứ 1 (đọc/ghi RAM), vào MEM/WB ở cạnh thứ 2,
    // ghi Register File ở cạnh thứ 3.
    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_mem_wb_block.vcd");
        $dumpvars(0, tb_mem_wb_block);
        // Mảng không tự hiện trên sóng: khai báo từng ô RAM và thanh ghi cần xem.
        for (i = 0; i < 4; i = i + 1)  $dumpvars(0, u_dmem.memory[i]);
        for (i = 0; i < 16; i = i + 1) $dumpvars(0, u_rf.registers[i]);
        #20 rst = 0;
        //  v  alu  data           pc+4   rd  ctrl    rsrc
        ex(1, 4,   32'hAAAABBBB,  0,     0,  3'b010, 0);   // sw: RAM[4] = 0xAAAABBBB (memory[1])
        ex(1, 4,   0,             0,     10, 3'b101, 1);   // lw x10: đọc lại RAM[4]
        ex(1, 100, 0,             0,     12, 3'b001, 0);   // lệnh ALU: x12 = 100
        ex(1, 0,   0,             32'h44, 1, 3'b001, 2);   // jal x1: x1 = PC + 4 = 0x44
        ex(1, 99,  0,             0,     0,  3'b001, 0);   // ghi x0 = 99: phải bị chặn
        ex(0, 8,   32'h12345678,  0,     13, 3'b011, 0);   // ô trống mang sw RAM[8] và ghi x13: không được ghi gì
        ex(0, 0,   0,             0,     0,  3'b000, 0);   // ô trống, kết thúc
        #30 $finish;                                       // chờ lệnh cuối ghi về
    end
endmodule
