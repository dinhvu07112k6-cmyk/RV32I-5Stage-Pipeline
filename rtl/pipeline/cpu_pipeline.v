// Five-stage CPU. Team implementations supply pipe_if_id,
// pipeline_execute, pipe_ex_mem, pipe_mem_wb, and pipeline_writeback.
// Xử lý hazard bằng 3 module:
// - forwarding_unit:     data hazard, chuyển tiếp MEM -> EX, WB -> EX, WB -> ID.
// - load_use_stall_unit: load-use hazard, dừng IF, ID 1 chu kỳ và chèn ô trống vào EX.
// - control_flush_unit:  control hazard, xóa 2 lệnh lấy nhầm khi BEQ nhảy hoặc JAL.
// Chương trình không cần chèn NOP nữa.
module cpu_pipeline (
    input wire clk, rst,
    output wire [31:0] pc_F, instr_F,
    output wire valid_W,
    output wire [4:0] rd_W,
    output wire [31:0] write_data_W,
    output wire wb_write_en
);
    reg  [31:0] pc_next;
    wire [31:0] target_E;
    wire redirect_E;

    wire valid_D;
    wire [31:0] pc_D, instr_D, rs1_value_D, rs2_value_D, imm_D;
    wire [31:0] rf_rs1_value_D, rf_rs2_value_D;
    wire [4:0] rs1_D, rs2_D, rd_D;
    wire alu_src_D, branch_D, jump_D, mem_read_D, mem_write_D, reg_write_D;
    wire [3:0] alu_ctrl_D;
    wire [1:0] result_src_D;

    wire valid_E;
    wire [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    wire [4:0] rs1_E, rs2_E, rd_E;
    wire alu_src_E, branch_E, jump_E, mem_read_E, mem_write_E, reg_write_E;
    wire [3:0] alu_ctrl_E;
    wire [1:0] result_src_E;
    wire [31:0] alu_result_E, store_data_E, pc_plus4_E;

    wire valid_M;
    wire [31:0] alu_result_M, store_data_M, pc_plus4_M, mem_data_M;
    wire [4:0] rd_M;
    wire mem_read_M, mem_write_M, reg_write_M;
    wire [1:0] result_src_M;
    wire store_en;

    wire [31:0] alu_result_W, mem_data_W, pc_plus4_W;
    wire reg_write_W;
    wire [1:0] result_src_W;

    // Tín hiệu hazard
    wire lw_stall, stall_F, stall_D;      // load-use: giữ IF, ID
    wire flush_D;                         // nhảy: xóa IF/ID
    wire flush_E_load, flush_E_branch;    // hai lý do xóa ID/EX
    wire flush_E;                         // xóa ID/EX khi có một trong hai lý do
    wire [1:0] forward_a_E, forward_b_E;  // nguồn chuyển tiếp của rs1, rs2 ở EX
    wire [31:0] rs1_fwd_E, rs2_fwd_E;     // rs1, rs2 đã chuyển tiếp

    // IF
    // Reset ở module PC có ưu tiên cao nhất, tiếp theo là redirect rồi stall.
    always @(*) begin
        if (redirect_E)
            pc_next = target_E;          // nhảy: lấy lệnh ở địa chỉ đích
        else if (stall_F)
            pc_next = pc_F;              // load-use: giữ PC, lấy lại lệnh cũ
        else
            pc_next = pc_F + 32'd4;      // bình thường
    end
    pc u_pc (.clk(clk), .rst(rst), .pc_next(pc_next), .pc_out(pc_F));
    instruction_memory u_imem (.addr(pc_F), .instr(instr_F));

    pipe_if_id u_if_id (
        .clk(clk), .rst(rst), .stall_D(stall_D), .flush_D(flush_D),
        .valid_F(1'b1), .pc_F(pc_F), .instr_F(instr_F),
        .valid_D(valid_D), .pc_D(pc_D), .instr_D(instr_D)
    );

    // ID
    assign rs1_D = instr_D[19:15];
    assign rs2_D = instr_D[24:20];
    assign rd_D = instr_D[11:7];

    // Decode the instruction held by IF/ID using the V1 control codes.
    wire decoded_alu_src, decoded_branch, decoded_jump;
    wire decoded_mem_read, decoded_mem_write, decoded_reg_write;
    wire [3:0] decoded_alu_ctrl;
    wire [1:0] decoded_result_src;

    control_unit u_control (
        .opcode(instr_D[6:0]), .funct3(instr_D[14:12]), .funct7(instr_D[31:25]),
        .alu_src(decoded_alu_src), .alu_ctrl(decoded_alu_ctrl),
        .branch(decoded_branch), .jump(decoded_jump),
        .mem_read(decoded_mem_read), .mem_write(decoded_mem_write),
        .reg_write(decoded_reg_write), .result_src(decoded_result_src)
    );
    assign alu_src_D = valid_D && decoded_alu_src;
    assign branch_D = valid_D && decoded_branch;
    assign jump_D = valid_D && decoded_jump;
    assign mem_read_D = valid_D && decoded_mem_read;
    assign mem_write_D = valid_D && decoded_mem_write;
    assign reg_write_D = valid_D && decoded_reg_write;
    assign alu_ctrl_D = valid_D ? decoded_alu_ctrl : 4'd0;
    assign result_src_D = valid_D ? decoded_result_src : 2'd0;

    // Register File đọc ra rf_rs*_value_D; forwarding_unit (phần B) sửa thành rs*_value_D.
    register_file u_rf (
        .clk(clk), .rst(rst), .rs1(rs1_D), .rs2(rs2_D), .rd(rd_W),
        .write_data(write_data_W), .reg_write(wb_write_en),
        .read_data1(rf_rs1_value_D), .read_data2(rf_rs2_value_D)
    );
    imm_generator u_imm (.instr(instr_D), .imm_ext(imm_D));

    pipe_id_ex u_id_ex (
        .clk(clk), .rst(rst), .flush_E(flush_E), .valid_D(valid_D),
        .pc_D(pc_D), .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D),
        .imm_D(imm_D), .rs1_D(rs1_D), .rs2_D(rs2_D), .rd_D(rd_D),
        .alu_src_D(alu_src_D), .branch_D(branch_D), .jump_D(jump_D),
        .mem_read_D(mem_read_D), .mem_write_D(mem_write_D), .reg_write_D(reg_write_D),
        .alu_ctrl_D(alu_ctrl_D), .result_src_D(result_src_D),
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E), .imm_E(imm_E),
        .rs1_E(rs1_E), .rs2_E(rs2_E), .rd_E(rd_E),
        .alu_src_E(alu_src_E), .branch_E(branch_E), .jump_E(jump_E),
        .mem_read_E(mem_read_E), .mem_write_E(mem_write_E), .reg_write_E(reg_write_E),
        .alu_ctrl_E(alu_ctrl_E), .result_src_E(result_src_E)
    );

    // EX: rs1, rs2 đi vào pipeline_execute là giá trị đã chuyển tiếp.
    pipeline_execute u_execute (
        .valid_E(valid_E), .pc_E(pc_E), .rs1_value_E(rs1_fwd_E),
        .rs2_value_E(rs2_fwd_E), .imm_E(imm_E),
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

    // MEM. RAM retains content on reset, but receives no store during reset.
    assign store_en = !rst && valid_M && mem_write_M;
    data_memory u_dmem (
        .clk(clk), .addr(alu_result_M), .write_data(store_data_M),
        .mem_read(!rst && valid_M && mem_read_M), .mem_write(store_en),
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

    // WB feeds the Register File back in ID.
    pipeline_writeback u_writeback (
        .rst(rst), .valid_W(valid_W), .rd_W(rd_W), .reg_write_W(reg_write_W),
        .result_src_W(result_src_W), .alu_result_W(alu_result_W),
        .mem_data_W(mem_data_W), .pc_plus4_W(pc_plus4_W),
        .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    // ======================== XỬ LÝ HAZARD ========================

    // Data hazard: forwarding.
    forwarding_unit u_forward (
        .rs1_E(rs1_E), .rs2_E(rs2_E),
        .rs1_value_E(rs1_value_E), .rs2_value_E(rs2_value_E),
        .valid_M(valid_M), .reg_write_M(reg_write_M), .rd_M(rd_M),
        .result_src_M(result_src_M), .alu_result_M(alu_result_M), .pc_plus4_M(pc_plus4_M),
        .wb_write_en(wb_write_en), .rd_W(rd_W), .write_data_W(write_data_W),
        .rs1_D(rs1_D), .rs2_D(rs2_D),
        .rf_rs1_value_D(rf_rs1_value_D), .rf_rs2_value_D(rf_rs2_value_D),
        .forward_a_E(forward_a_E), .forward_b_E(forward_b_E),
        .rs1_fwd_E(rs1_fwd_E), .rs2_fwd_E(rs2_fwd_E),
        .rs1_value_D(rs1_value_D), .rs2_value_D(rs2_value_D)
    );

    // Load-use hazard: stall.
    // Chỉ so các nguồn thực sự được lệnh sử dụng. I-type/LW không đọc rs2;
    // JAL không đọc rs1/rs2. Truyền x0 cho nguồn không dùng vì rd_E phải khác x0.
    wire uses_rs1_D = (decoded_reg_write && !decoded_jump) ||
                      decoded_mem_write || decoded_branch;
    wire uses_rs2_D = (instr_D[6:0] == 7'b0110011 && decoded_reg_write) ||
                      decoded_mem_write || decoded_branch;
    load_use_stall_unit u_stall (
        .valid_E(valid_E), .mem_read_E(mem_read_E), .rd_E(rd_E),
        .valid_D(valid_D), .rs1_D(uses_rs1_D ? rs1_D : 5'd0),
        .rs2_D(uses_rs2_D ? rs2_D : 5'd0),
        .lw_stall(lw_stall), .stall_F(stall_F), .stall_D(stall_D), .flush_E(flush_E_load)
    );

    // Control hazard: flush.
    control_flush_unit u_flush (
        .redirect_E(redirect_E), .flush_D(flush_D), .flush_E(flush_E_branch)
    );

    // ID/EX bị xóa khi load-use (chèn ô trống) hoặc khi nhảy (lệnh lấy nhầm).
    assign flush_E = flush_E_load || flush_E_branch;
endmodule
