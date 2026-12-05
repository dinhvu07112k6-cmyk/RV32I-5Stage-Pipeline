// Chức năng: xử lý CONTROL HAZARD bằng kĩ thuật FLUSH (xóa lệnh lấy nhầm).
//
// Control hazard: BEQ và JAL chỉ biết có nhảy hay không ở tầng EX (redirect_E).
// Trong lúc chờ, IF vẫn lấy tiếp các lệnh nằm ngay sau theo PC + 4.
//   Ví dụ:  beq x1, x2, L      // ở EX: biết là nhảy
//           add ...            // đang ở ID   -> lấy nhầm
//           sub ...            // đang ở IF   -> lấy nhầm
//       L:  or  ...            // lệnh đúng phải chạy tiếp
//
// Cách xử lý: khi redirect_E = 1, ở cạnh lên clk tiếp theo:
//   flush_D = 1: xóa IF/ID, lệnh đang ở IF (sub) không vào ID.
//   flush_E = 1: xóa ID/EX, lệnh đang ở ID (add) không vào EX.
//   Cùng cạnh lên đó PC nhận target_E (phần này nằm trong cpu_pipeline).
// Hai lệnh lấy nhầm biến thành ô trống (valid = 0): không ghi thanh ghi, không ghi bộ nhớ.
// Mỗi lần nhảy mất 2 chu kỳ.
// BEQ không nhảy thì redirect_E = 0, không xóa gì: các lệnh lấy theo PC + 4 là lệnh đúng.
module control_flush_unit (
    input  wire redirect_E,   // 1: lệnh ở EX là JAL, hoặc BEQ có rs1 = rs2
    output wire flush_D,      // xóa IF/ID
    output wire flush_E       // xóa ID/EX
);

    // Bước 1: có nhảy thì lệnh đang ở IF là lệnh lấy nhầm: xóa IF/ID.
    assign flush_D = redirect_E;

    // Bước 2: có nhảy thì lệnh đang ở ID cũng là lệnh lấy nhầm: xóa ID/EX.
    assign flush_E = redirect_E;

endmodule
