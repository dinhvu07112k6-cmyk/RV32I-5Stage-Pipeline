// Chức năng: thanh ghi tầng IF/ID, chuyển lệnh vừa lấy ở IF sang tầng ID.
// - Chốt valid_F, pc_F, instr_F tại cạnh lên clock.
// - Reset đồng bộ mức 1: đưa tất cả đầu ra về 0 (valid_D = 0 là ô trống).
// - Theo giao diện ID6: chưa có cổng stall, flush.
module pipe_if_id (
    input  wire        clk,
    input  wire        rst,
    input  wire        valid_F,
    input  wire [31:0] pc_F,
    input  wire [31:0] instr_F,
    output reg         valid_D,
    output reg  [31:0] pc_D,
    output reg  [31:0] instr_D
);

    always @(posedge clk) begin
        if (rst) begin
            valid_D <= 1'b0;
            pc_D    <= 32'b0;
            instr_D <= 32'b0;
        end else begin
            valid_D <= valid_F;
            pc_D    <= pc_F;
            instr_D <= instr_F;
        end
    end

endmodule
