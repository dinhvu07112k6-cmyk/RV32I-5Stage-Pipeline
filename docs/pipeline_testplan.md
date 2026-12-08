# Kế hoạch kiểm thử CPU RV32I 5 tầng pipeline

Bản CPU tuần tự (V1) cùng các chương trình của nó được lưu ở tag `v1-single-cycle`. Mọi kiểm thử dưới đây chạy trên `rtl/common/` và `rtl/pipeline/`.

Nguyên tắc: ít testbench, mỗi testbench một mục tiêu rõ ràng, tự in **PASS/FAIL** bằng các phép so sánh đơn giản (giá trị thực tế `===` giá trị mong đợi), và vẫn ghi dạng sóng để xem bằng GTKWave.

## Cách chạy

```bash
./simulation/run_pipeline.sh                      # cả 3 nhóm
./simulation/run_pipeline.sh integration system   # một hoặc vài nhóm: unit | integration | system
gtkwave simulation/vcd/tb_cpu_pipeline_basic.vcd  # mở dạng sóng
```

Trên Windows dùng `./simulation/run_pipeline.ps1` (tham số `-Groups`, `-IcarusBin`, `-IcarusLib`). Log nằm ở `simulation/logs/<tên>.log`, sóng ở `simulation/vcd/<tên>.vcd`. Các file `.out`, `.vcd`, `.log` không đưa vào git.

Script báo **FAIL** khi biên dịch lỗi, `vvp` thoát khác 0, hoặc log có dòng `FAIL:` / `RESULT: FAIL`. Mỗi testbench integration và system in từng phép so (`... OK` hoặc `FAIL: ... mong đợi ...`) rồi một dòng `RESULT: PASS <tên> ...` hoặc `RESULT: FAIL <tên> <số lỗi>`. Cảnh báo `$readmemh ... Not enough words` (chương trình ngắn hơn 256 ô nhớ) và `VCD warning: array word ...` là bình thường.

Kết quả lần chạy gần nhất: 23 testbench (17 unit, 4 integration, 2 system), **23 PASS, 0 FAIL**.

## Các mức kiểm thử

| Mức | Thư mục | Testbench | Nội dung |
|---|---|---|---|
| Đơn vị | `tb/unit/` | `tb_<module>.v` | Mỗi người kiểm module mình viết (giữ nguyên, không thuộc phạm vi tài liệu này). |
| Tích hợp | `tb/integration/` | `tb_front_end_link`, `tb_back_end_link` | Nối một phần các tầng, **chưa có** forwarding, stall, flush: luồng điều khiển và luồng dữ liệu. |
| Tích hợp | `tb/integration/` | `tb_cpu_pipeline_basic`, `tb_cpu_pipeline_hazards` | Chạy trên `cpu_pipeline` thật: pipeline chạy chồng lấp khi không có hazard; forwarding, stall, flush khi có hazard. |
| Hệ thống | `tb/system/` | `tb_cpu_pipeline_all_instr`, `tb_cpu_pipeline_fibonacci` | Chạy chương trình hoàn chỉnh tới lệnh `halt`, so thanh ghi và RAM với kết quả đúng ISA. |

Chương trình dùng (`programs/pipeline/`): `basic.hex`, `hazard.hex`, `all_instr.hex`, `fibonacci.hex`. Mỗi dòng của file `.hex` có ghi lệnh hợp ngữ và kết quả đúng ISA ở chú thích.

## Kiểm thử tích hợp

| Testbench | Mục tiêu | Đầu vào | Mong đợi (PASS khi) |
|---|---|---|---|
| `tb_front_end_link` | Luồng điều khiển IF → ID → EX → PC: lệnh nhảy ở EX đổi được PC, và có đúng 2 lệnh lấy nhầm tới EX (lý do cần flush) | 5 lệnh nạp thẳng vào Instruction Memory: `addi`, `beq x0, x0` (luôn rẽ, không cần nạp sẵn thanh ghi), 2 lệnh lấy nhầm, `jal` về 0 | 6 chu kỳ liên tiếp, mỗi chu kỳ `pc_F`, `pc_E`, `redirect_E` đúng bảng ở đầu file; khi nhảy, `target_E` = 0x10 (BEQ) và 0x00 (JAL) |
| `tb_back_end_link` | Luồng dữ liệu EX → MEM → WB → Register File → ID: 3 nguồn ghi về (ALU, RAM, PC + 4) đúng; kết quả ghi về đọc lại được ở ID | Testbench giả làm bộ giải mã: `addi x1`, 3 NOP, `addi x2, x1, 1`, `sw x1`, `lw x3`, `jal x4` (3 NOP vì chưa có forwarding) | x1 = 5, x2 = 6, memory[2] (địa chỉ 8) = 5, x3 = 5, x4 = 0x20 |
| `tb_cpu_pipeline_basic` | 5 tầng chạy chồng lấp: 6 lệnh độc lập xong trong 10 chu kỳ | `basic.hex`: `addi x1..x6, x0, 10..60` | Ở chu kỳ 5, IF/ID/EX/MEM/WB giữ lệnh 5/4/3/2/1; x1..x6 = 10..60; 6 lệnh, 10 chu kỳ, 0 stall, 0 nhảy |
| `tb_cpu_pipeline_hazards` | Forwarding, stall, flush trong CPU thật | `hazard.hex` (10 lệnh, cố ý không chèn NOP, mỗi loại hazard một trường hợp tiêu biểu) | Bảng dưới; đúng 1 lần stall và 1 lần nhảy |

Hai testbench đầu cố ý **không** có phần hazard để thấy vấn đề mà phần hazard giải quyết: `tb_front_end_link` cho thấy 2 lệnh lấy nhầm vẫn tới EX (cần flush), `tb_back_end_link` cho thấy lệnh đọc phải cách lệnh ghi 3 lệnh (cần forwarding). Hai testbench sau chạy trên CPU hoàn chỉnh.

`tb_cpu_pipeline_hazards`: mỗi trường hợp ghi vào một thanh ghi riêng. Nếu cơ chế xử lý không hoạt động, thanh ghi đó ra giá trị ở cột "Nếu thiếu", nên đọc log là biết cơ chế nào hỏng.

| Trường hợp | Thanh ghi | Mong đợi | Nếu thiếu | Xử lý bởi |
|---|---|---|---|---|
| Ghi x1 = 5 | x1 | 5 | | |
| Đọc x1 ngay sau lệnh ghi (cách 1 lệnh) | x2 | 6 | 1 | forwarding MEM → EX (`forward_a_E = 10`) |
| Đọc x1 cách 2 lệnh | x3 | 7 | 2 | forwarding WB → EX (`forward_a_E = 01`) |
| LW rồi dùng ngay (load-use) | x5 | 6 | 0 | stall 1 chu kỳ (`stall_F = 1`) rồi forwarding WB → EX |
| 2 lệnh ngay sau BEQ rẽ | x6, x7 | 0 | 1 | flush (`redirect_E = 1`) |
| Số chu kỳ stall / số lần nhảy | | 1 / 1 | | chỉ stall khi thật sự có load-use |

Cột "Nếu thiếu" là giá trị đo được khi gài lỗi vào một bản sao RTL (không sửa `rtl/`): tắt forwarding MEM → EX thì x2 = 1; tắt forwarding WB → EX thì x3 = 2 (và x5 = 1); tắt stall thì x5 = 0 và số stall = 0; tắt flush thì x6 = x7 = 1. Ngoài ra cộng sai địa chỉ đích làm `tb_front_end_link` FAIL, chương trình không tới `halt` làm testbench FAIL hết giờ.

## Kiểm thử hệ thống

| Testbench | Mục tiêu | Đầu vào | Mong đợi (PASS khi) |
|---|---|---|---|
| `tb_cpu_pipeline_all_instr` | Đủ 16 loại lệnh trên CPU pipeline, mỗi loại chạy ít nhất một lần và ghi vào một thanh ghi riêng | `all_instr.hex` (20 lệnh, không chèn NOP) | x1..x14 đúng ISA (add 7, sub 13, and 8, or −1, xor −9, slt 1, sll 20, srl 0x7FFFFFFE, andi 2, ori 15, slti 1, lw 7), memory[0] (địa chỉ 0) = 7 (sw), x15 = x17 = 0 (lệnh sau BEQ/JAL bị flush), x16 = 0x48 (JAL ghi PC + 4) |
| `tb_cpu_pipeline_fibonacci` | Thực thi một bài toán hoàn chỉnh | `fibonacci.hex` (12 lệnh: vòng lặp ghi a ra RAM rồi tính (a, b) = (b, a + b), 10 vòng) | memory[0..9] (địa chỉ 0, 4, …, 36) = 0, 1, 1, 2, 3, 5, 8, 13, 21, 34 (testbench tự tính bằng F(n) = F(n−1) + F(n−2)); memory[10] (địa chỉ 40) = 0 và x5 = 40: vòng lặp dừng đúng, không ghi thừa |

Cả hai chờ lệnh `halt` (BEQ nhảy về chính nó) đi tới WB. Nếu sau 2000 chu kỳ chưa tới, testbench in `FAIL: hết giờ, chương trình chưa tới halt`. Hai chương trình không chèn NOP, nên chỉ đúng khi forwarding và flush cùng hoạt động.

## Xử lý hazard

CPU có ba khối (xem `docs/pipeline_interface.md`):

- `forwarding_unit`: data hazard. Chuyển tiếp MEM → EX, WB → EX (ưu tiên MEM vì mới hơn), và WB → ID (Register File không đọc xuyên).
- `load_use_stall_unit`: LW ở EX mà lệnh ở ID đọc đúng thanh ghi LW ghi → giữ PC và IF/ID 1 chu kỳ, chèn ô trống vào EX.
- `control_flush_unit`: BEQ rẽ hoặc JAL ở EX → xóa IF/ID và ID/EX (2 lệnh lấy nhầm), PC nhận địa chỉ đích.

Từng khối được kiểm riêng ở `tb/unit/` (`tb_forwarding_unit`, `tb_load_use_stall_unit`, `tb_control_flush_unit`); `tb_cpu_pipeline_hazards` kiểm chúng phối hợp trong CPU thật.

## Hiệu năng

### Phương pháp đo

`tb/system/perf_monitor.vh` là bộ đếm gắn vào `cpu_pipeline` bằng một dòng trong testbench, dùng trong 4 testbench `basic`, `hazards`, `all_instr`, `fibonacci`. Bộ đếm chạy từ cạnh lên đầu tiên sau khi nhả reset tới khi chương trình xong, rồi in một dòng `PERF`; `run_pipeline.sh` gom các dòng này thành bảng ở cuối.

- Chương trình có `halt` (`hazard`, `all_instr`, `fibonacci`): xong khi `halt` đi tới WB.
- `basic` không có `halt`: xong khi đủ 6 lệnh tới WB (tham số `STOP_LENH = 6`).

| Đại lượng | Cách đếm |
|---|---|
| Lệnh | Số lệnh hoàn thành ở WB (`valid_W = 1`), tính cả NOP và `halt` |
| Chu kỳ | Số cạnh lên xung nhịp |
| Stall | Số chu kỳ `stall_F = 1` (load-use) |
| Nhảy | Số lần chuyển hướng PC: BEQ rẽ hoặc JAL (`redirect_E = 1`), không tính `halt` |
| CPI | Chu kỳ / Lệnh |
| IPC | Lệnh / Chu kỳ = 1 / CPI |

### Công thức

**Chu kỳ = Lệnh + 4 + 2 × Nhảy + Stall**

- **4**: chi phí lấp đầy pipeline. Lệnh đầu tiên cần 5 chu kỳ để tới WB; sau đó, nếu không có hazard, mỗi chu kỳ hoàn thành thêm 1 lệnh. Vậy N lệnh cần N + 4 chu kỳ.
- **2 × Nhảy**: BEQ/JAL quyết định ở EX, khi đó 2 lệnh lấy nhầm đã ở IF và ID và bị flush, mất 2 chu kỳ.
- **Stall**: mỗi load-use mất 1 chu kỳ.

So sánh với CPU single-cycle theo mô hình lý thuyết, giả định 5 giai đoạn có độ trễ bằng nhau (T) và bỏ qua chi phí thanh ghi pipeline:

- Single-cycle: mỗi lệnh 1 chu kỳ dài 5T → thời gian = Lệnh × 5T.
- Pipeline: chu kỳ dài T → thời gian = Chu kỳ × T.
- **Speedup = (Lệnh × 5T) / (Chu kỳ × T) = 5 × Lệnh / Chu kỳ = 5 × IPC**. Tối đa là 5 khi chương trình rất dài và không có hazard.

### Kết quả

| Chương trình | Lệnh | Chu kỳ | Stall | Nhảy | CPI | IPC | Speedup |
|---|---|---|---|---|---|---|---|
| basic | 6 | 10 | 0 | 0 | 1,67 | 0,60 | 3,00 |
| hazard | 8 | 15 | 1 | 1 | 1,88 | 0,53 | 2,67 |
| all_instr | 18 | 26 | 0 | 2 | 1,44 | 0,69 | 3,46 |
| fibonacci | 74 | 98 | 0 | 10 | 1,32 | 0,76 | 3,78 |

Phân tích chu kỳ theo công thức (chu kỳ mất = lấp đầy + flush + stall):

| Chương trình | Lệnh | Lấp đầy | Flush (2 × Nhảy) | Stall | Tổng chu kỳ | Chu kỳ mất |
|---|---|---|---|---|---|---|
| basic | 6 | 4 | 0 | 0 | 10 | 4 (40 %) |
| hazard | 8 | 4 | 2 | 1 | 15 | 7 (47 %) |
| all_instr | 18 | 4 | 4 | 0 | 26 | 8 (31 %) |
| fibonacci | 74 | 4 | 20 | 0 | 98 | 24 (24 %) |

### Nhận xét

- **Lấp đầy pipeline** là chi phí cố định 4 chu kỳ. Với chương trình ngắn như `basic` (6 lệnh) nó chiếm 40 % số chu kỳ, nên CPI = 1,67 dù không có hazard nào; chương trình càng dài thì phần này càng nhỏ và CPI tiến về 1.
- **Flush do rẽ nhánh** là chi phí lớn nhất ở chương trình thật: 20/98 chu kỳ ở `fibonacci` (mỗi vòng lặp có một JAL quay lại). Muốn giảm thì phải quyết định rẽ nhánh sớm hơn (ở ID) hoặc đoán rẽ nhánh.
- **Stall** chỉ xảy ra với load-use (1 lần ở `hazard`), mỗi lần 1 chu kỳ. Các trường hợp đọc ngay sau lệnh ghi khác đều được forwarding giải quyết mà không mất chu kỳ nào.
- **Speedup lý thuyết 2,7–3,8** so với single-cycle, chưa tới 5 vì ba chi phí trên. Đây là con số lý tưởng: thực tế các tầng không trễ bằng nhau (chu kỳ pipeline bằng tầng chậm nhất) và thanh ghi pipeline thêm độ trễ, nên speedup thật thấp hơn.

## Đọc dạng sóng `tb_cpu_pipeline_basic` bằng GTKWave

```bash
./simulation/run_pipeline.sh integration
gtkwave simulation/vcd/tb_cpu_pipeline_basic.vcd
```

Kéo các tín hiệu (trong `tb_cpu_pipeline_basic` → `dut`): `clk`, `rst`, `pc_F`, `instr_F`, `valid_D`, `rd_D`, `valid_E`, `rd_E`, `valid_M`, `rd_M`, `valid_W`, `rd_W`, `wb_write_en`, `stall_F`, `flush_D`, `flush_E`, `u_rf.registers[1..6]`; và `perf.chu_ky`, `perf.lenh`. Đặt `pc_F` hiển thị hex, `rd_*` và thanh ghi hiển thị decimal.

Cách đọc: rd của lệnh k là k (lệnh `addi xk`), nên nhìn `rd_D`, `rd_E`, `rd_M`, `rd_W` là biết lệnh nào đang ở tầng nào. Đọc giá trị ngay trước mỗi cạnh lên (reset nhả ở 20 ns, cạnh C1 ở 25 ns, mỗi chu kỳ 10 ns). Log của testbench in đúng bảng này:

| Chu kỳ | Cạnh | IF | ID | EX | MEM | WB | Ghi về |
|---|---|---|---|---|---|---|---|
| C1 | 25 ns | 1 | – | – | – | – | |
| C2 | 35 ns | 2 | 1 | – | – | – | |
| C3 | 45 ns | 3 | 2 | 1 | – | – | |
| C4 | 55 ns | 4 | 3 | 2 | 1 | – | |
| C5 | 65 ns | 5 | 4 | 3 | 2 | 1 | x1 = 10 |
| C6 | 75 ns | 6 | 5 | 4 | 3 | 2 | x2 = 20 |
| C7 | 85 ns | – | 6 | 5 | 4 | 3 | x3 = 30 |
| C8 | 95 ns | – | – | 6 | 5 | 4 | x4 = 40 |
| C9 | 105 ns | – | – | – | 6 | 5 | x5 = 50 |
| C10 | 115 ns | – | – | – | – | 6 | x6 = 60 |

Điểm cần chỉ ra trên sóng:

- **Chồng lấp**: các giá trị `rd_*` tạo thành đường chéo, mỗi chu kỳ mỗi lệnh tiến một tầng. Ở C5, cả 5 tầng đều có lệnh (5, 4, 3, 2, 1): CPU đang làm 5 lệnh cùng lúc.
- **Vì sao 6 lệnh trong 10 chu kỳ**: lệnh 1 cần 5 chu kỳ đi qua 5 tầng (C1–C5). Từ đó mỗi chu kỳ một lệnh tới WB, `registers[k]` đổi ngay sau cạnh C(k + 4). Lệnh 6 xong ở C10: 6 + 4 = 10. Single-cycle cần 6 chu kỳ dài (6 × 5T = 30T), pipeline cần 10 chu kỳ ngắn (10T): nhanh gấp 3.
- **Không hazard**: `stall_F`, `flush_D`, `flush_E` luôn bằng 0 vì 6 lệnh không phụ thuộc nhau và không có lệnh nhảy.
- `perf.lenh` tăng 1 mỗi chu kỳ từ C5; khi `perf.chu_ky = 10` thì `perf.lenh = 6` và `perf.done` lên 1.

Có thể xem tương tự `tb_cpu_pipeline_hazards.vcd`: `stall_F` lên 1 một chu kỳ ở cặp load-use, `redirect_E`/`flush_D`/`flush_E` lên 1 ở BEQ rẽ, `forward_a_E` = 10 và 01 ở các lệnh `addi x2`, `addi x3` (bảng thời điểm trong `docs/huong_dan_chay_va_xem_song.docx`).

## Lưu ý về thiết kế

- `pipeline_execute.v` tự cài ALU riêng, không dùng `rtl/common/alu.v` và `mux2_1.v`; lỗi trong hai module này không ảnh hưởng CPU pipeline.
- `hazard.hex` chỉ giữ các trường hợp tiêu biểu nên không còn trường hợp riêng cho đọc cách 3 lệnh (forwarding WB → ID). Đường này vẫn được kiểm gián tiếp: tắt nó trong một bản sao RTL thì `tb_cpu_pipeline_hazards` và `all_instr` FAIL; và được kiểm riêng ở `tb_forwarding_unit`.
- Một số đường trong `forwarding_unit` không bao giờ dùng tới trong CPU ghép, chỉ `tb_forwarding_unit` kiểm được: chuyển tiếp PC + 4 của JAL (2 lệnh sau JAL luôn bị flush) và chặn chuyển tiếp LW từ MEM (load-use stall đã đợi trước).
- Khi thêm cổng mới vào một module, biên dịch với `iverilog -Wportbind` để tìm testbench quên nối: cổng vào bị hở mang giá trị `z` và có thể chạy "đúng" một cách tình cờ.
- Bộ kiểm thử integration và system chỉ so kết quả các chương trình trên. Lỗi trong một module mà các chương trình này không chạm tới (ví dụ bit 0 immediate của SW, vì mọi offset đều chia hết cho 4) phải được bắt ở kiểm thử đơn vị của module đó.
