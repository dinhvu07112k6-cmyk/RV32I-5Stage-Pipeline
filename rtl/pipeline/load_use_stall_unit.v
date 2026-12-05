// Chức năng: xử lý LOAD-USE HAZARD bằng kĩ thuật STALL (dừng pipeline).
//
// Load-use hazard: lệnh LW đang ở EX, lệnh ngay sau nó (đang ở ID) cần đúng thanh ghi LW sẽ ghi.
//   Ví dụ:  lw  x5, 0(x1)      // dữ liệu x5 chỉ có ở cuối tầng MEM
//           add x6, x5, x7     // cần x5 ở EX ngay chu kỳ sau
// Forwarding không cứu được, vì lúc add vào EX thì LW mới ở MEM, dữ liệu chưa có.
//
// Cách xử lý: dừng 1 chu kỳ.
//   stall_F = 1: giữ PC, lệnh ở IF được lấy lại.
//   stall_D = 1: giữ IF/ID, lệnh add đứng yên ở ID.
//   flush_E = 1: xóa ID/EX, đưa một ô trống (bubble) vào EX thay cho add.
// Chu kỳ sau: LW sang MEM, ô trống ở EX, add vẫn ở ID (lúc này không stall nữa).
// Chu kỳ sau nữa: LW ở WB, add vào EX, forwarding_unit lấy dữ liệu LW từ WB.
//
// So cả rs1 và rs2 của lệnh ở ID, kể cả khi lệnh đó không dùng tới (ví dụ ADDI không dùng rs2).
// Khi đó có thể dừng thừa 1 chu kỳ, nhưng kết quả vẫn đúng.
module load_use_stall_unit (
    // ---- Lệnh đang ở EX ----
    input  wire       valid_E,      // 1: ở EX có lệnh thật
    input  wire       mem_read_E,   // 1: lệnh ở EX là LW
    input  wire [4:0] rd_E,         // thanh ghi LW sẽ ghi

    // ---- Lệnh đang ở ID ----
    input  wire       valid_D,      // 1: ở ID có lệnh thật
    input  wire [4:0] rs1_D,        // số thanh ghi nguồn 1 của lệnh ở ID
    input  wire [4:0] rs2_D,        // số thanh ghi nguồn 2 của lệnh ở ID

    // ---- Đầu ra ----
    output wire       lw_stall,     // 1: phát hiện load-use hazard
    output wire       stall_F,      // giữ PC
    output wire       stall_D,      // giữ IF/ID
    output wire       flush_E       // xóa ID/EX (chèn ô trống)
);

    // Bước 1: lệnh ở EX có phải LW thật, ghi vào thanh ghi khác x0 không?
    wire load_in_E;
    assign load_in_E = valid_E && mem_read_E && (rd_E != 5'd0);

    // Bước 2: lệnh ở ID có đọc đúng thanh ghi LW sẽ ghi không?
    wire id_uses_rd_E;
    assign id_uses_rd_E = valid_D && ((rs1_D == rd_E) || (rs2_D == rd_E));

    // Bước 3: cả hai điều kiện cùng đúng thì có load-use hazard.
    assign lw_stall = load_in_E && id_uses_rd_E;

    // Bước 4: khi có hazard: giữ IF, giữ ID, xóa EX.
    assign stall_F = lw_stall;
    assign stall_D = lw_stall;
    assign flush_E = lw_stall;

endmodule
