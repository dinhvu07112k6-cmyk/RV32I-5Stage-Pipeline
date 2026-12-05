// Chức năng: thanh ghi tầng IF/ID, chuyển lệnh vừa lấy ở IF sang tầng ID.
// - Chốt valid_F, pc_F, instr_F tại cạnh lên clock.
// - Reset đồng bộ mức 1: đưa tất cả đầu ra về 0 (valid_D = 0 là ô trống).
// - flush_D = 1 (control hazard): xóa giống reset, lệnh lấy nhầm thành ô trống.
// - stall_D = 1 (load-use hazard): giữ nguyên giá trị, lệnh ở ID đứng yên 1 chu kỳ.
// - Thứ tự ưu tiên: rst, rồi flush_D, rồi stall_D.
module pipe_if_id (
    input  wire        clk,
    input  wire        rst,
    input  wire        stall_D,     // 1: giữ nguyên (do load_use_stall_unit)
    input  wire        flush_D,     // 1: xóa thành ô trống (do control_flush_unit)
    input  wire        valid_F,
    input  wire [31:0] pc_F,
    input  wire [31:0] instr_F,
    output reg         valid_D,
    output reg  [31:0] pc_D,
    output reg  [31:0] instr_D
);

    always @(posedge clk) begin
        if (rst || flush_D) begin
            // Reset hoặc flush: ô trống.
            valid_D <= 1'b0;
            pc_D    <= 32'b0;
            instr_D <= 32'b0;
        end else if (stall_D) begin
            // Stall: giữ nguyên lệnh đang ở ID.
            valid_D <= valid_D;
            pc_D    <= pc_D;
            instr_D <= instr_D;
        end else begin
            // Bình thường: nhận lệnh mới từ IF.
            valid_D <= valid_F;
            pc_D    <= pc_F;
            instr_D <= instr_F;
        end
    end

endmodule
