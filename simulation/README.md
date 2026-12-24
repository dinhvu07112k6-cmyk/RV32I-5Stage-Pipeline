# Mô phỏng CPU Pipeline

Chạy mô phỏng theo [hướng dẫn sử dụng](../docs/huong_dan_su_dung.md). Các ví dụ dạng sóng bên dưới dùng nhóm `integration`.

## Tệp đầu ra

Script dùng `iverilog` để biên dịch RTL cùng từng testbench, sau đó dùng `vvp` để chạy mô phỏng. Các thư mục sau được tạo khi chạy.

| Đường dẫn tính từ gốc dự án | Nội dung |
|---|---|
| `simulation/build/` | Tệp mô phỏng `.out` |
| `simulation/logs/` | Log `.log` theo tên testbench |
| `simulation/vcd/` | Dạng sóng `.vcd` do testbench xuất |

## Đọc kết quả

- **RESULT: PASS** cho biết các phép so sánh của testbench đã đạt.
- **OK (chi tao dang song)** được tính vào tổng PASS của script. Với các bài này cần xem sóng để đánh giá tín hiệu.
- **FAIL** hoặc **COMPILE FAIL** cho biết có lỗi kiểm thử hoặc biên dịch. Mở log cùng tên để tìm nguyên nhân.

## Quan sát bằng GTKWave

Sau khi chạy nhóm tích hợp, mở một trong hai tệp sau từ thư mục gốc.

```bash
gtkwave simulation/vcd/tb_cpu_pipeline_basic.vcd
gtkwave simulation/vcd/tb_cpu_pipeline_hazards.vcd
```

Trong GTKWave, mở cây testbench, chọn CPU `dut` và thêm các tín hiệu cần xem. Dùng `clk` làm mốc khi so sánh hai chu kỳ liên tiếp.

| Tình huống | Dấu hiệu cần tìm |
|---|---|
| Lệnh độc lập trong `basic` | Theo dõi `rd_D`, `rd_E`, `rd_M`, `rd_W` để thấy chỉ số đích đi qua từng tầng |
| Chuyển tiếp trong `hazards` | Xem `forward_a_E`, `forward_b_E` và giá trị `rs1_fwd_E`, `rs2_fwd_E` đưa vào EX |
| Lệnh dùng ngay dữ liệu của LW | Khi `stall_F` và `stall_D` bật, PC và IF/ID giữ nguyên. Sau cạnh lên, `valid_E` về 0 |
| Nhánh được lấy | Khi `redirect_E` bật, đối chiếu `target_E` với PC sau cạnh lên và kiểm tra hai ô bị hủy qua `valid_D`, `valid_E` |

## Đọc bảng hiệu năng

Các testbench dùng [perf_monitor.vh](../tb/system/perf_monitor.vh) in dòng `PERF`. Bộ đếm ghi nhận số lệnh hợp lệ đến WB, số chu kỳ, số chu kỳ chờ load-use và số lần đổi hướng. Lệnh dừng tự nhảy được tính vào số lệnh nhưng không tính vào số lần đổi hướng.

- **CPI** bằng số chu kỳ chia cho số lệnh hoàn thành.
- **IPC** bằng số lệnh hoàn thành chia cho số chu kỳ.
- **Speedup** là ước tính lý thuyết với giả định năm tầng có độ trễ bằng nhau.

Ví dụ, bài `basic` có 6 lệnh độc lập. Theo [kế hoạch kiểm thử](../docs/pipeline_testplan.md), 6 lệnh cần 10 chu kỳ khi tính cả 4 chu kỳ lấp đầy pipeline. CPI dự kiến là 1,67 và IPC là 0,60.

[Hướng dẫn xem sóng chi tiết](../docs/huong_dan_chay_va_xem_song.docx) · [Về trang dự án](../README.md)
