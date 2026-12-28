# Chạy mô phỏng CPU RV32I Pipeline

## Chuẩn bị

Tải và giải nén toàn bộ dự án từ GitHub hoặc lấy mã nguồn bằng Git.

```bash
git clone https://github.com/dinhvu07112k6-cmyk/RV32I-5Stage-Pipeline.git
cd RV32I-5Stage-Pipeline
```

Cài Icarus Verilog để biên dịch và mô phỏng. Cài thêm GTKWave nếu cần xem dạng sóng. Kiểm tra trình biên dịch và chương trình chạy mô phỏng trong terminal.

```bash
iverilog -V
vvp -V
```

Nếu Windows chưa nhận lệnh, có thể chỉ rõ thư mục chứa cả hai tệp thực thi. Thay đường dẫn mẫu bằng đường dẫn cài đặt trên máy.

```powershell
./simulation/run_pipeline.ps1 -IcarusBin 'C:/iverilog/bin' -Groups integration
```

## Chạy kiểm thử

Mở terminal tại thư mục gốc của repository và chọn lệnh phù hợp với môi trường đang dùng.

### Chạy toàn bộ kiểm thử

**Windows PowerShell**

```powershell
powershell -ExecutionPolicy Bypass -File .\simulation\run_pipeline.ps1
```

**Linux, macOS hoặc Git Bash**

```bash
bash simulation/run_pipeline.sh
```

### Chạy riêng từng nhóm

| Nhóm | Phạm vi |
|---|---|
| `unit` | Kiểm tra từng module, gồm các thanh ghi giữa tầng và các khối xử lý hazard |
| `integration` | Kiểm tra kết nối giữa các khối, chương trình cơ bản và các tình huống hazard |
| `system` | Chạy chương trình kiểm tra 16 lệnh và Fibonacci, theo dõi số chu kỳ, stall, CPI và IPC |

Ví dụ chạy hai nhóm tích hợp và hệ thống trong PowerShell

```powershell
./simulation/run_pipeline.ps1 -Groups integration,system
```

Lệnh tương ứng trong Bash

```bash
bash simulation/run_pipeline.sh integration system
```

Sau khi chạy, xem [cách đọc log, mở dạng sóng và kiểm tra hiệu năng](../simulation/README.md).

## Khi gặp lỗi

- Nếu không tìm thấy chương trình `.hex`, kiểm tra thư mục `programs/pipeline/` và chạy lại từ thư mục gốc.
- Nếu có `COMPILE FAIL`, mở log của testbench và xử lý lỗi biên dịch đầu tiên trước khi xem dạng sóng.
- Nếu gặp cảnh báo `Not enough words` từ `$readmemh`, chương trình mẫu có thể ngắn hơn bộ nhớ. Kiểm tra dòng kết quả cuối cùng của testbench.

[Danh mục tài liệu](README.md) · [Về trang dự án](../README.md)
