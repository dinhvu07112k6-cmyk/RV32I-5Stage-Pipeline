# RV32I 5-Stage Pipeline CPU

**Bài tập lớn MI4344 – Kiến trúc máy tính – Nhóm 4**

## 1. Giới thiệu thành viên và phân công

| Thành viên | MSSV | GitHub | Phụ trách |
|---|---|---|---|
| Phạm Đình Vũ | 202419021 | [@dinhvu07112k6-cmyk](https://github.com/dinhvu07112k6-cmyk) | PC, Control Unit, thanh ghi ID/EX, tích hợp CPU và phối hợp xử lý hazard, quản lý mã nguồn |
| Trần Quốc Hùng | 202418909 | [@HungkookVN](https://github.com/HungkookVN) | Tầng EX, thanh ghi EX/MEM, kiểm thử thực thi và phân tích phụ thuộc dữ liệu |
| Đinh Thế Vinh | 202419017 | [@Vithx06](https://github.com/Vithx06) | Bộ nhớ lệnh và dữ liệu, Register File, thanh ghi MEM/WB và ghi kết quả |
| Nguyễn Khắc An Phú | 202418961 | [@phuan-tech](https://github.com/phuan-tech) | Kiểm thử tích hợp và hệ thống, phân tích dạng sóng và đo hiệu năng |
| Lê Xuân Tùng | 202419013 | [@KinoStriker](https://github.com/KinoStriker) | Thanh ghi IF/ID, xử lý hazard, tài liệu và sơ đồ thiết kế |

## 2. Giới thiệu dự án

Nhóm thiết kế và mô phỏng CPU RISC-V 32 bit bằng Verilog, hỗ trợ 16 lệnh thuộc RV32I.

- Tổ chức pipeline 5 tầng IF → ID → EX → MEM → WB.
- Xử lý hazard dữ liệu và điều khiển bằng forwarding, stall và flush.
- Kiểm thử từng module, kiểm thử tích hợp và đo hiệu năng CPU qua mô phỏng.

## 3. Cấu trúc Repository

Cây dưới đây liệt kê các tệp chính dùng để mô phỏng và kiểm thử CPU pipeline 5 tầng. Bắt đầu từ [cpu_pipeline.v](rtl/pipeline/cpu_pipeline.v) để xem cách kết nối các tầng IF → ID → EX → MEM → WB.

```text
RV32I-5Stage-Pipeline/
├── rtl/
│   ├── common/                       # Các khối cơ bản dùng trong pipeline
│   │   ├── pc.v
│   │   ├── instruction_memory.v
│   │   ├── control_unit.v
│   │   ├── register_file.v
│   │   ├── imm_generator.v
│   │   └── data_memory.v
│   └── pipeline/
│       ├── cpu_pipeline.v            # Kết nối năm tầng và xử lý hazard
│       ├── pipe_if_id.v              # Chốt PC và mã lệnh
│       ├── pipe_id_ex.v              # Chốt toán hạng và tín hiệu điều khiển
│       ├── pipe_ex_mem.v             # Chuyển kết quả EX sang MEM
│       ├── pipe_mem_wb.v             # Chuyển các nguồn kết quả sang WB
│       ├── pipeline_execute.v        # Tính toán và quyết định nhánh, nhảy
│       ├── pipeline_writeback.v      # Chọn kết quả và cấp quyền ghi thanh ghi
│       ├── forwarding_unit.v         # Chuyển tiếp dữ liệu
│       ├── load_use_stall_unit.v     # Phát hiện phụ thuộc ngay sau LW
│       └── control_flush_unit.v      # Hủy lệnh sai đường khi đổi hướng
├── tb/
│   ├── unit/                         # Kiểm thử từng module
│   ├── integration/                  # Kiểm thử kết nối và hoạt động phối hợp
│   │   ├── tb_front_end_link.v
│   │   ├── tb_back_end_link.v
│   │   ├── tb_cpu_pipeline_basic.v
│   │   └── tb_cpu_pipeline_hazards.v
│   └── system/
│       ├── tb_cpu_pipeline_all_instr.v
│       ├── tb_cpu_pipeline_fibonacci.v
│       └── perf_monitor.vh           # Theo dõi hiệu năng
├── programs/pipeline/                # Chương trình mã máy dùng cho mô phỏng
│   ├── basic.hex
│   ├── hazard.hex
│   ├── all_instr.hex
│   └── fibonacci.hex
├── simulation/
│   ├── README.md                     # Đọc log, dạng sóng và hiệu năng
│   ├── run_pipeline.ps1              # Windows PowerShell
│   └── run_pipeline.sh               # Linux, macOS hoặc Git Bash
└── docs/
    ├── README.md                     # Danh mục tài liệu
    ├── module_interface.md           # Giao diện các module dùng chung
    ├── huong_dan_su_dung.md          # Cài đặt và chạy mô phỏng
    ├── pipeline_interface.md         # Giao diện các module pipeline
    ├── pipeline_testplan.md          # Phạm vi và tiêu chí kiểm thử
    ├── huong_dan_chay_va_xem_song.docx
    ├── kich_ban_kiem_thu.docx
    └── Báo_Cáo_KTMT.pdf
```

## 4. Tập lệnh hỗ trợ

16 lệnh RV32I đã được nhóm lựa chọn:

| Nhóm | Instruction |
|---|---|
| ALU với thanh ghi (R)      | ADD, SUB, AND, OR, XOR, SLT, SLL, SRL |
| ALU với hằng số (I)      | ADDI, ANDI, ORI, SLTI |
| Load/Store  | LW, SW |
| Branch/Jump | BEQ, JAL |

## 5. Công cụ phát triển

- Ngôn ngữ: Verilog
- Code Editor: VS Code
- Compiler/Simulator: Icarus Verilog
- Waveform Viewer: GTKWave
- Version Control: Git/GitHub

## 6. Hướng dẫn sử dụng

Cài Icarus Verilog và mở terminal tại thư mục gốc của dự án. Chọn một trong hai lệnh để chạy cả ba nhóm kiểm thử.

| Môi trường | Lệnh |
|---|---|
| Windows PowerShell | `powershell -ExecutionPolicy Bypass -File ./simulation/run_pipeline.ps1` |
| Linux, macOS hoặc Git Bash | `bash simulation/run_pipeline.sh` |

Script in kết quả ra terminal và lưu log trong `simulation/logs/`. Dùng GTKWave để mở các tệp dạng sóng trong `simulation/vcd/`.

- [Chuẩn bị công cụ và chạy từng nhóm kiểm thử](docs/huong_dan_su_dung.md)
- [Đọc log, dạng sóng và chỉ số hiệu năng](simulation/README.md)
- [Danh mục tài liệu kỹ thuật và kiểm thử](docs/README.md)
- [Báo cáo dự án](docs/Báo_Cáo_KTMT.pdf)

## 7. Quy định làm việc chung

1. Mỗi thành viên tự phát triển các module theo phân công.
2. Code Verilog đặt trong `rtl/`, testbench đặt trong `tb/` theo từng loại:
   - `unit/`: Người viết module tự kiểm thử chức năng cơ bản.
   - `integration/`: Người phụ trách kiểm thử kết nối và phối hợp giữa các module.
   - `system/`: Người phụ trách kiểm thử CPU hoàn chỉnh bằng chương trình RV32I.
3. Tài liệu kỹ thuật lưu trong `docs/`, kết quả mô phỏng lưu trong `simulation/`.
4. Thống nhất tên module, các cổng tín hiệu, độ rộng dữ liệu và quy ước reset trước khi tích hợp.
5. Mỗi thành viên làm việc trên branch riêng, không chỉnh sửa trực tiếp `main`.
6. Sau khi hoàn thành một phần công việc, Commit với nội dung mô tả rõ thay đổi.
7. Tạo Pull Request để kiểm tra trước khi merge vào `main`.
8. Mỗi module phải được người lập trình tự kiểm thử trước khi bàn giao; người phụ trách kiểm thử sẽ kiểm tra độc lập trước khi tích hợp.
9. Nếu phát hiện lỗi, thông báo cho thành viên phụ trách để phối hợp sửa và kiểm thử lại.

## 8. Tiến độ phát triển CPU Pipeline

Các mốc dưới đây ghi nhận những hạng mục đã được đưa vào mã nguồn của nhóm.

| Thời gian | Hạng mục | Trạng thái |
|---|---|---|
| 27/11–02/12/2026 | Triển khai bốn thanh ghi giữa tầng và tích hợp CPU pipeline 5 tầng trong `cpu_pipeline.v` | Hoàn thành |
| 05/12/2026 | Tích hợp forwarding, stall khi có phụ thuộc load-use và flush khi đổi hướng | Hoàn thành |
| 06–09/12/2026 | Bổ sung đo hiệu năng, cập nhật kiểm thử tích hợp và hệ thống, hoàn thiện kiểm thử MEM và WB | Hoàn thành |
| 22/12/2026 | Cập nhật testbench của `control_flush_unit` và kế hoạch kiểm thử trong [PR #27](https://github.com/dinhvu07112k6-cmyk/RV32I-5Stage-Pipeline/pull/27) | Hoàn thành |

## 9. Lưu ý

Repository là nơi lưu trữ mã nguồn chung của nhóm. Các thành viên chủ động cập nhật tiến độ và trao đổi khi gặp khó khăn, đặc biệt là những vấn đề liên quan đến giao diện module và tích hợp CPU.

**Trưởng đội lập trình & phát triển:** Phạm Đình Vũ.
