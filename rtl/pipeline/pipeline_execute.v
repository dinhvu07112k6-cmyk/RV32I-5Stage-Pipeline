module pipeline_execute (
    input         valid_E,
    input         alu_src_E,
    input         branch_E,
    input         jump_E,
    input  [31:0] pc_E,
    input  [31:0] rs1_value_E,
    input  [31:0] rs2_value_E,
    input  [31:0] imm_E,
    input  [3:0]  alu_ctrl_E,

    output [31:0] alu_result_E,
    output [31:0] store_data_E,
    output [31:0] pc_plus4_E,
    output [31:0] target_E,
    output        redirect_E
);

    // 1. Dữ liệu ghi bộ nhớ (SW)
    assign store_data_E = rs2_value_E;

    // 2. Tính địa chỉ PC + 4 và địa chỉ đích rẽ nhánh/nhảy (PC + Imm)
    assign pc_plus4_E = pc_E + 32'd4;
    assign target_E   = pc_E + imm_E;

    // 3. MUX chọn toán hạng thứ hai cho ALU
    wire [31:0] src_b = alu_src_E ? imm_E : rs2_value_E;

    // 4. Khối tính toán ALU
    reg [31:0] alu_res;
    always @(*) begin
        case (alu_ctrl_E)
            4'b0000: alu_res = rs1_value_E + src_b;                           // ADD, ADDI, LW, SW
            4'b0001: alu_res = rs1_value_E - src_b;                           // SUB, BEQ
            4'b0010: alu_res = rs1_value_E & src_b;                           // AND, ANDI
            4'b0011: alu_res = rs1_value_E | src_b;                           // OR, ORI
            4'b0100: alu_res = rs1_value_E ^ src_b;                           // XOR
            4'b0101: alu_res = ($signed(rs1_value_E) < $signed(src_b)) ? 32'd1 : 32'd0; // SLT, SLTI
            4'b0110: alu_res = rs1_value_E << src_b[4:0];                     // SLL
            4'b0111: alu_res = rs1_value_E >> src_b[4:0];                     // SRL
            default: alu_res = 32'b0;
        endcase
    end
    assign alu_result_E = alu_res;

    // 5. Cờ rẽ nhánh/nhảy redirect_E
    wire zero = (rs1_value_E == rs2_value_E);
    assign redirect_E = valid_E & (jump_E | (branch_E & zero));

endmodule