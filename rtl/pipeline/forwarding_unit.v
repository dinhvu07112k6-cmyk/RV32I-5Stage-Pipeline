// Chức năng: xử lý DATA HAZARD bằng kĩ thuật FORWARDING (chuyển tiếp).
//
// Data hazard: lệnh sau cần một thanh ghi mà lệnh trước chưa ghi xong vào Register File.
//   Ví dụ:  add x1, x2, x3     // ghi x1 ở WB
//           sub x4, x1, x5     // cần x1 ngay ở EX, lúc đó add mới ở MEM
// Forwarding: không chờ ghi vào Register File, lấy luôn kết quả đang nằm ở tầng sau.
//
// Module có 2 phần:
//   Phần A. Chuyển tiếp vào EX: chọn rs1, rs2 cho lệnh đang ở EX từ 1 trong 3 nguồn.
//     forward = 2'b00: dùng giá trị đọc ở ID (không có hazard)
//     forward = 2'b10: lấy kết quả của lệnh đang ở MEM (lệnh ngay trước)
//     forward = 2'b01: lấy write_data_W của lệnh đang ở WB (lệnh trước 2 vị trí)
//     Cả MEM và WB cùng khớp thì lấy MEM, vì lệnh ở MEM mới hơn.
//     Lệnh ở MEM là LW thì KHÔNG lấy từ MEM: dữ liệu LW chỉ có ở cuối tầng MEM.
//     Trường hợp đó load_use_stall_unit dừng pipeline 1 chu kỳ, rồi lấy từ WB.
//   Phần B. Chuyển tiếp vào ID (WB -> ID):
//     Register File ghi ở cạnh lên clk. Lệnh ở ID đọc cùng chu kỳ với lệnh ghi ở WB
//     sẽ đọc phải giá trị cũ (lệnh trước 3 vị trí). Nếu rd_W trùng rs của lệnh ở ID
//     thì lấy luôn write_data_W.
//
// Mã chọn 00, 01, 10 giống ForwardAE, ForwardBE trong sách Harris & Harris.
module forwarding_unit (
    // ---- Phần A: lệnh đang ở EX ----
    input  wire [4:0]  rs1_E,            // số thanh ghi nguồn 1 của lệnh ở EX
    input  wire [4:0]  rs2_E,            // số thanh ghi nguồn 2 của lệnh ở EX
    input  wire [31:0] rs1_value_E,      // giá trị rs1 đã đọc ở ID, đi qua ID/EX
    input  wire [31:0] rs2_value_E,      // giá trị rs2 đã đọc ở ID, đi qua ID/EX

    // ---- Lệnh đang ở MEM (nguồn chuyển tiếp thứ nhất) ----
    input  wire        valid_M,          // 1: ở MEM có lệnh thật
    input  wire        reg_write_M,      // 1: lệnh ở MEM sẽ ghi thanh ghi
    input  wire [4:0]  rd_M,             // thanh ghi lệnh ở MEM sẽ ghi
    input  wire [1:0]  result_src_M,     // 00 ALU, 01 LW, 10 JAL (PC + 4)
    input  wire [31:0] alu_result_M,     // kết quả ALU của lệnh ở MEM
    input  wire [31:0] pc_plus4_M,       // PC + 4 của lệnh ở MEM (giá trị JAL ghi)

    // ---- Lệnh đang ở WB (nguồn chuyển tiếp thứ hai) ----
    input  wire        wb_write_en,      // 1: lệnh ở WB đang ghi thanh ghi
    input  wire [4:0]  rd_W,             // thanh ghi lệnh ở WB đang ghi
    input  wire [31:0] write_data_W,     // giá trị lệnh ở WB đang ghi

    // ---- Phần B: lệnh đang ở ID ----
    input  wire [4:0]  rs1_D,            // số thanh ghi nguồn 1 của lệnh ở ID
    input  wire [4:0]  rs2_D,            // số thanh ghi nguồn 2 của lệnh ở ID
    input  wire [31:0] rf_rs1_value_D,   // giá trị rs1 đọc từ Register File
    input  wire [31:0] rf_rs2_value_D,   // giá trị rs2 đọc từ Register File

    // ---- Đầu ra ----
    output reg  [1:0]  forward_a_E,      // nguồn của rs1 ở EX: 00 ID/EX, 10 MEM, 01 WB
    output reg  [1:0]  forward_b_E,      // nguồn của rs2 ở EX: 00 ID/EX, 10 MEM, 01 WB
    output reg  [31:0] rs1_fwd_E,        // rs1 đã chuyển tiếp, đưa vào pipeline_execute
    output reg  [31:0] rs2_fwd_E,        // rs2 đã chuyển tiếp, đưa vào pipeline_execute
    output reg  [31:0] rs1_value_D,      // rs1 ở ID sau khi chuyển tiếp từ WB
    output reg  [31:0] rs2_value_D       // rs2 ở ID sau khi chuyển tiếp từ WB
);

    // ======================== PHẦN A: CHUYỂN TIẾP VÀO EX ========================

    // Bước 1: lệnh ở MEM có được làm nguồn chuyển tiếp không?
    //   - phải là lệnh thật, có ghi thanh ghi, và không ghi vào x0;
    //   - không phải LW (result_src_M = 01), vì dữ liệu LW chưa có.
    wire mem_can_forward;
    assign mem_can_forward = valid_M && reg_write_M && (rd_M != 5'd0)
                             && ((result_src_M == 2'b00) || (result_src_M == 2'b10));

    // Bước 2: giá trị lệnh ở MEM sẽ ghi.
    //   JAL ghi PC + 4; các lệnh tính toán ghi kết quả ALU.
    reg [31:0] mem_value;
    always @(*) begin
        if (result_src_M == 2'b10)
            mem_value = pc_plus4_M;
        else
            mem_value = alu_result_M;
    end

    // Bước 3: lệnh ở WB có được làm nguồn chuyển tiếp không?
    //   wb_write_en đã gồm: lệnh thật, có ghi thanh ghi, rd_W khác x0, không reset.
    wire wb_can_forward;
    assign wb_can_forward = wb_write_en;

    // Bước 4: chọn nguồn cho rs1 của lệnh ở EX. Xét MEM trước, rồi mới tới WB.
    always @(*) begin
        if (mem_can_forward && (rd_M == rs1_E))
            forward_a_E = 2'b10;             // lấy từ MEM
        else if (wb_can_forward && (rd_W == rs1_E))
            forward_a_E = 2'b01;             // lấy từ WB
        else
            forward_a_E = 2'b00;             // không có hazard
    end

    // Bước 5: chọn nguồn cho rs2 của lệnh ở EX, cùng cách như rs1.
    always @(*) begin
        if (mem_can_forward && (rd_M == rs2_E))
            forward_b_E = 2'b10;             // lấy từ MEM
        else if (wb_can_forward && (rd_W == rs2_E))
            forward_b_E = 2'b01;             // lấy từ WB
        else
            forward_b_E = 2'b00;             // không có hazard
    end

    // Bước 6: bộ chọn 3 đường cho rs1.
    always @(*) begin
        case (forward_a_E)
            2'b10:   rs1_fwd_E = mem_value;
            2'b01:   rs1_fwd_E = write_data_W;
            default: rs1_fwd_E = rs1_value_E;
        endcase
    end

    // Bước 7: bộ chọn 3 đường cho rs2.
    //   rs2 đã chuyển tiếp dùng cho cả ALU, so sánh BEQ và dữ liệu ghi của SW.
    always @(*) begin
        case (forward_b_E)
            2'b10:   rs2_fwd_E = mem_value;
            2'b01:   rs2_fwd_E = write_data_W;
            default: rs2_fwd_E = rs2_value_E;
        endcase
    end

    // ======================== PHẦN B: CHUYỂN TIẾP VÀO ID ========================

    // Bước 8: rs1 của lệnh ở ID trùng thanh ghi WB đang ghi thì lấy write_data_W.
    //   wb_write_en = 1 thì rd_W khác x0, nên x0 luôn giữ giá trị 0.
    always @(*) begin
        if (wb_write_en && (rd_W == rs1_D))
            rs1_value_D = write_data_W;
        else
            rs1_value_D = rf_rs1_value_D;
    end

    // Bước 9: rs2 của lệnh ở ID, cùng cách như rs1.
    always @(*) begin
        if (wb_write_en && (rd_W == rs2_D))
            rs2_value_D = write_data_W;
        else
            rs2_value_D = rf_rs2_value_D;
    end

endmodule
