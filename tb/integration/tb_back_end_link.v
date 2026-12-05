`timescale 1ns/1ps

// Giữa các khối ID/EX -> EX -> MEM -> WB -> Register File, và vòng ghi về WB -> Register File -> ID.
// Mục tiêu: chứng minh vòng dữ liệu EX -> MEM -> WB -> Register File -> ID khép kín: kết quả ghi
//   về đọc lại được ở ID, SW rồi LW cùng địa chỉ đúng, JAL ghi PC + 4. Bắt lỗi ghi về sai thanh
//   ghi hoặc sai chu kỳ; cho thấy khoảng cách tối thiểu giữa ghi và đọc là 3 lệnh (cơ sở để
//   thiết kế forwarding).
// Testbench đóng vai bộ giải mã, mỗi chu kỳ một lệnh; rs1/rs2 đọc thật từ Register File.
// Xem: simulation/vcd/tb_back_end_link.vcd (u_rf.registers[...] và u_dmem.memory[...])
//
// Mong đợi khi kết thúc:
//   x1 = 5; x5 = x1 + 1 = 6 (đọc sau 3 NOP vì testbench không nối forwarding_unit, flush_E = 0;
//   forwarding được kiểm trong tb_forwarding_unit, tb_cpu_pipeline_hazards)
//   RAM[8] = 6 (memory[2]); x6 = 6 (lw ngay sau sw); x7 = x6 + x5 = 12; x8 = 0x3C (jal ở 0x38)
//
// Sóng ĐÚNG (kéo valid_D, pc_D, rd_D, rs1_D, rs1_value_D, alu_result_E, rd_W, write_data_W, wb_write_en,
// u_rf.registers[1, 5..8], u_dmem.memory[2]; đọc ngay sau mỗi cạnh lên):
//   sau cạnh   sự kiện                                        kết quả
//   45 ns      addi x1 ở WB: rd_W = 1, write_data_W = 5       x1 = 5 (sau cạnh 55 ns)
//   65 ns      addi x5 ở ID đọc x1: rs1_value_D = 5           <- đọc được giá trị mới nhờ 3 NOP
//   85 ns      addi x5 ở WB: rd_W = 5, write_data_W = 6       x5 = 6 (sau cạnh 95 ns)
//   125 ns     sw ở MEM ghi RAM[8] ở chính cạnh này           memory[2] = 6
//   135 ns     lw ở WB: rd_W = 6, write_data_W = 6            x6 = 6 (sau cạnh 145 ns)
//   155 ns     add x7 ở ID đọc x6: rs1_value_D = 6
//   175 ns     add ở WB: rd_W = 7, write_data_W = 0xC         x7 = 12 (sau cạnh 185 ns)
//   185 ns     jal ở WB: rd_W = 8, write_data_W = 0x3C        x8 = 0x3C (sau cạnh 195 ns)
//   Quy tắc: mỗi lần wb_write_en = 1, registers[rd_W] nhận write_data_W ở cạnh lên kế tiếp.
//
// Sóng SAI thường gặp -> nguyên nhân:
//   - x1 không bao giờ lên 5                          -> đường WB -> Register File chưa nối (rd_W, wb_write_en).
//   - Giá trị 5 ghi vào thanh ghi khác x1             -> rd đi lệch tầng (rd_W của lệnh khác).
//   - rs1_value_D = 0 ở 65 ns, kết quả x5 = 1         -> Register File ghi trễ, hoặc bớt NOP (cần đủ 3).
//   - memory[2] = 0                                   -> SW không ghi RAM (store_data hoặc mem_write sai).
//   - x6 = 8 (địa chỉ) thay vì 6                      -> result_src chọn nhầm ALU cho LW.
//   - x8 = 0 hoặc 0x38                                -> JAL không ghi PC + 4.
module tb_back_end_link;
    //==================== Tín hiệu ====================
    // reg _D: testbench giả làm bộ giải mã ở ID (số hiệu thanh ghi, imm, bit điều khiển).
    // rs1_value_D, rs2_value_D là wire vì được đọc thật từ Register File.
    reg         clk = 0, rst = 1;
    reg         valid_D = 0, alu_src_D = 0, jump_D = 0, mem_read_D = 0, mem_write_D = 0, reg_write_D = 0;
    reg  [31:0] pc_D = 32'hFFFFFFFC, imm_D = 0;         // lệnh đầu tiên nằm ở PC = 0x00
    reg  [4:0]  rs1_D = 0, rs2_D = 0, rd_D = 0;
    reg  [1:0]  result_src_D = 0;
    wire [31:0] rs1_value_D, rs2_value_D;
    // Các tầng phía sau: _E (EX), _M (MEM), _W (WB). wb_write_en, rd_W, write_data_W quay về Register File.
    wire        valid_E, alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E, redirect_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E, alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire [4:0]  rd_E, rd_M, rd_W;
    wire [3:0]  alu_ctrl_E;
    wire [1:0]  result_src_E, result_src_M, result_src_W;
    wire        valid_M, mem_read_M, mem_write_M, reg_write_M, valid_W, reg_write_W, wb_write_en;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W, write_data_W;

    //==================== ID: Register File (cổng ghi nối từ WB) ====================
    // Vòng phản hồi WB -> ID: cổng đọc phục vụ lệnh ở ID, cổng ghi nhận kết quả từ WB.
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1_D), .rs2(rs2_D),
        .rd(rd_W), .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(rs1_value_D), .read_data2(rs2_value_D)
    );

    // ID/EX: không flush, không có lệnh BEQ (branch_D = 0).
    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(1'b0), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rd_D(rd_D), .rs1_D(rs1_D), .rs2_D(rs2_D),
        .alu_src_D(alu_src_D), .branch_D(1'b0), .jump_D(jump_D),
        .mem_read_D(mem_read_D), .mem_write_D(mem_write_D), .reg_write_D(reg_write_D),
        .alu_ctrl_D(4'd0), .result_src_D(result_src_D),          // các lệnh ở đây đều dùng ADD
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    //==================== EX ====================
    // Không có forwarding_unit: rs1, rs2 lấy thẳng từ ID/EX, nên lệnh đọc phải chờ lệnh ghi đi hết tới WB.
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .alu_src_E(alu_src_E), .alu_ctrl_E(alu_ctrl_E),
        .branch_E(branch_E), .jump_E(jump_E),
        .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .target_E(target_E), .redirect_E(redirect_E)
    );

    pipe_ex_mem u_ex_mem (
        .clk(clk), .rst(rst),
        .valid_E(valid_E), .alu_result_E(alu_result_E), .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E), .rd_E(rd_E), .mem_read_E(mem_read_E),
        .mem_write_E(mem_write_E), .reg_write_E(reg_write_E), .result_src_E(result_src_E),
        .valid_M(valid_M), .alu_result_M(alu_result_M), .store_data_M(store_data_M),
        .pc_plus4_M(pc_plus4_M), .rd_M(rd_M), .mem_read_M(mem_read_M),
        .mem_write_M(mem_write_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M)
    );

    //==================== MEM ====================
    // Chỉ đọc/ghi RAM khi không reset và lệnh hợp lệ (giống cpu_pipeline.v).
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M),
        .mem_write(!rst && valid_M && mem_write_M),
        .read_data(mem_data_M)
    );

    pipe_mem_wb u_mem_wb (
        .clk(clk), .rst(rst), .valid_M(valid_M),
        .alu_result_M(alu_result_M), .mem_data_M(mem_data_M), .pc_plus4_M(pc_plus4_M),
        .rd_M(rd_M), .reg_write_M(reg_write_M), .result_src_M(result_src_M),
        .valid_W(valid_W), .alu_result_W(alu_result_W), .mem_data_W(mem_data_W),
        .pc_plus4_W(pc_plus4_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W)
    );

    //==================== WB ====================
    // Chọn giá trị ghi về (ALU, dữ liệu LW, PC + 4) và bật wb_write_en cho Register File.
    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W),
        .mem_data_W(mem_data_W), .pc_plus4_W(pc_plus4_W),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    // Clock chu kỳ 10 ns: cạnh lên tại 5, 15, 25... ns.
    always #5 clk = ~clk;

    //==================== Task giả làm bộ giải mã ====================
    // id: chờ 10 ns (1 chu kỳ) rồi đưa một lệnh vào ID; PC tự tăng 4 (lệnh đầu ở 0x00).
    // Tham số:  v = valid_D (0: ô trống)    rd, rs1, rs2 = số hiệu thanh ghi    imm = immediate
    //           ctrl = {alu_src, jump, mem_read, mem_write, reg_write}
    //           rsrc = result_src (0 ALU, 1 dữ liệu LW, 2 PC + 4)
    task id(input v, input [4:0] rd, rs1, rs2, input [31:0] imm, input [4:0] ctrl, input [1:0] rsrc);
        begin
            #10 {valid_D, rd_D, rs1_D, rs2_D, imm_D, alu_src_D, jump_D, mem_read_D, mem_write_D,
                 reg_write_D, result_src_D} = {v, rd, rs1, rs2, imm, ctrl, rsrc};
            pc_D = pc_D + 4;
        end
    endtask
    // Các task dưới gọi id với bit điều khiển của từng lệnh, để kịch bản đọc như hợp ngữ.
    // Tham số viết theo thứ tự trong hợp ngữ: sw(rs2, imm, rs1) là sw rs2, imm(rs1).
    task addi(input [4:0] rd, rs1, input [31:0] imm); id(1, rd, rs1, 0, imm, 5'b10001, 0); endtask
    task add (input [4:0] rd, rs1, rs2);              id(1, rd, rs1, rs2, 0, 5'b00001, 0); endtask
    task sw  (input [4:0] rs2, input [31:0] imm, input [4:0] rs1); id(1, 0, rs1, rs2, imm, 5'b10010, 0); endtask
    task lw  (input [4:0] rd, input [31:0] imm, input [4:0] rs1);  id(1, rd, rs1, 0, imm, 5'b10101, 1); endtask
    task jal (input [4:0] rd);                        id(1, rd, 0, 0, 8, 5'b01001, 2); endtask
    task nop;                                         id(0, 0, 0, 0, 0, 5'b00000, 0); endtask

    //==================== Kịch bản ====================
    // Lệnh ghi và lệnh đọc cùng thanh ghi phải cách nhau 3 NOP: lệnh ghi cần đi hết tới WB
    // và ghi vào Register File thì lệnh đọc ở ID mới thấy giá trị mới.
    integer i;
    initial begin
        $dumpfile("simulation/vcd/tb_back_end_link.vcd");
        $dumpvars(0, tb_back_end_link);
        // Mảng không tự hiện trên sóng: khai báo từng ô RAM và thanh ghi cần xem.
        for (i = 0; i < 4; i = i + 1)  $dumpvars(0, u_dmem.memory[i]);
        for (i = 0; i < 9; i = i + 1)  $dumpvars(0, u_rf.registers[i]);
        #10 rst = 0;
        addi(1, 0, 5);  nop; nop; nop;     // x1 = 5
        addi(5, 1, 1);  nop; nop; nop;     // x5 = x1 + 1 = 6
        sw(5, 8, 0);                       // RAM[8] = x5 (memory[2])
        lw(6, 8, 0);    nop; nop; nop;     // x6 = RAM[8]; không cần NOP trước: SW đã ghi RAM khi LW tới MEM
        add(7, 6, 5);                      // x7 = x6 + x5 = 12
        jal(8);                            // x8 = pc + 4 = 0x3C
        nop; nop; nop; nop;                // chờ jal đi hết tới WB
        #10 $finish;
    end
endmodule
