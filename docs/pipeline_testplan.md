# Kế hoạch kiểm thử CPU RV32I 5 tầng pipeline

Bản CPU tuần tự (V1) được lưu ở tag `v1-single-cycle`. Mọi kiểm thử dưới đây chạy trên `rtl/common/` và `rtl/pipeline/`.

## Cách chạy

```bash
./simulation/run_pipeline.sh                      # cả 3 nhóm
./simulation/run_pipeline.sh unit system          # một hoặc vài nhóm: unit | integration | system
./simulation/run_pipeline.sh --vcd integration    # 2 testbench tự kiểm tra (tb_pipeline_pc, tb_cpu_pipeline_hazards) cũng ghi dạng sóng
gtkwave simulation/vcd/tb_cpu_pipeline_sum.vcd    # mở dạng sóng
```

Trên Windows dùng `./simulation/run_pipeline.ps1` (tham số `-Groups`, `-Vcd`, `-IcarusBin`, `-IcarusLib`). Log nằm ở `simulation/logs/`. Các file `.out`, `.vcd`, `.log` không đưa vào git.

Script báo **FAIL** khi biên dịch lỗi, `vvp` thoát khác 0 (`$fatal`), hoặc log có dòng `[FAIL]`, `FAIL:`, `RESULT: FAIL`, `TESTS FAILED`. Ngoài ra:

- `tb/unit/`: kiểm thử đơn vị do người viết module làm. Script in dòng PASS của testbench nếu có. Một số testbench cũ (`tb_alu`, `tb_imm_generator`, `tb_mux2_1`, `tb_pipe_ex_mem`, `tb_pipeline_execute`) chỉ tạo dạng sóng và được báo `OK`.
- `tb/integration/` và `tb/system/`: phần lớn **chỉ tạo dạng sóng**, viết dễ hiểu nhất có thể (nối module, clock, đưa tín hiệu vào, `$dumpfile`), ghi `simulation/vcd/<tên>.vcd`; giá trị mong đợi ghi trong chú thích ở đầu file, mở sóng bằng GTKWave để so. Riêng `tb_pipeline_pc` và `tb_cpu_pipeline_hazards` (nhóm integration) **tự kiểm tra**.
- Thanh ghi và RAM là mảng, GTKWave chỉ thấy khi được ghi riêng từng phần tử (`$dumpvars(0, dut.u_rf.registers[i])`). Khi chạy, vvp in cảnh báo `VCD warning: array word ... will conflict with an escaped identifier`: bình thường, bỏ qua.

## Các mức kiểm thử

| Mức | Thư mục | Testbench | Nội dung |
|---|---|---|---|
| Đơn vị | `tb/unit/` | `tb_<module>.v` | Mỗi người kiểm module mình viết. Ba khối hazard: `tb_forwarding_unit`, `tb_load_use_stall_unit`, `tb_control_flush_unit` (từng trường hợp, rồi nối với `pipe_if_id`/`pipe_id_ex` để xem stall, flush qua từng cạnh lên). |
| Tích hợp từng khối | `tb/integration/` | `tb_fetch_block`, `tb_decode_block`, `tb_execute_block`, `tb_mem_wb_block` | IF, ID, EX, MEM + WB, mỗi khối gồm các module và thanh ghi tầng của nó, nối giống `cpu_pipeline.v` nhưng **không có** forwarding, stall, flush (các cổng đó nối 0). |
| Tích hợp giữa các khối | `tb/integration/` | `tb_front_end_link`, `tb_back_end_link` | IF → ID → EX với vòng rẽ nhánh về PC; EX → MEM → WB → Register File → ID với vòng ghi về. Cũng không có forwarding, stall, flush, nên lệnh sai đường vẫn tới EX và chương trình phải chèn NOP. |
| Tích hợp CPU có hazard | `tb/integration/` | `tb_pipeline_pc`, `tb_cpu_pipeline_hazards` | Chạy trên `cpu_pipeline` thật (xem mục Xử lý hazard). |
| Hệ thống | `tb/system/` | `tb_cpu_pipeline_*` | Chạy chương trình trên `cpu_pipeline` tới lệnh `halt`; xem `pc_F`, 32 thanh ghi và 16 ô RAM đầu tiên trên sóng. |

Kiểm thử hệ thống:

| Testbench | Chương trình | Nội dung |
|---|---|---|
| `tb_cpu_pipeline_all_instr` | `programs/pipeline/all_instr.hex` | Đủ 16 lệnh V1, số âm, ghi x0, BEQ rẽ/không rẽ, rẽ tới/lùi, JAL, vòng lặp |
| `tb_cpu_pipeline_sum` | `programs/pipeline/sum_1_to_n.hex` | 1 + … + 10 = 55 |
| `tb_cpu_pipeline_fibonacci` | `programs/pipeline/fibonacci.hex` | 10 số Fibonacci trong RAM |
| `tb_cpu_pipeline_hazard` | `programs/pipeline/hazard.hex` | Forwarding, load-use, flush (xem bên dưới) |
| `tb_cpu_pipeline_sum_100` | `programs/pipeline/sum_1_to_100.hex` | 1 + … + 100 = 5050; chương trình dài để đo CPI (xem mục Hiệu năng) |
| `tb_cpu_pipeline_perf_nop` | `programs/pipeline/nop/*.hex` | Bản cũ có chèn NOP của sum, fibonacci, all_instr, chạy trên 3 CPU song song; chỉ để so hiệu năng |

Giá trị mong đợi của các chương trình được tính bằng bộ mô phỏng tập lệnh (ISS), không lấy từ chính CPU. Ba chương trình `all_instr`, `sum_1_to_n`, `fibonacci` **không chèn NOP** (chỉ còn 2 NOP đệm sau `halt`): lệnh đọc đứng ngay sau lệnh ghi, lệnh ngay sau BEQ/JAL rẽ là lệnh thật. Vì vậy chúng dựa vào forwarding và flush để ra đúng; tắt một trong hai thì kết quả sai. Chúng không có cặp load-use nên không gây stall; stall được kiểm ở `hazard.hex` và `tb_cpu_pipeline_hazards`.

## Hiệu năng

Mỗi testbench system gắn `perf_monitor` (`tb/system/perf_monitor.vh`). Bộ đếm chạy từ khi nhả reset tới khi lệnh `halt` đi hết tới WB, rồi in một dòng `PERF`. `run_pipeline.sh` gom các dòng này thành bảng ở cuối. Đây chỉ là số đo: testbench không tự kết luận PASS/FAIL, giá trị mong đợi ghi ở đầu mỗi file.

| Cột | Ý nghĩa |
|---|---|
| Lệnh | Số lệnh hoàn thành ở WB (`valid_W`), tính cả NOP và `halt` |
| NOP | Số NOP (`0x00000013`) thật sự đi vào EX; NOP bị flush không tính |
| Chu kỳ | Số chu kỳ xung nhịp |
| Stall | Số chu kỳ stall load-use (`stall_F`) |
| Nhảy | Số lần BEQ rẽ / JAL (`redirect_E`), không tính `halt` |
| CPI | Chu kỳ / Lệnh |
| CPI có ích | Chu kỳ / (Lệnh − NOP): NOP không làm việc có ích nên không tính là lệnh |

Mọi chương trình đều thỏa: **chu kỳ = lệnh + 4 + 2 × nhảy + stall**. 4 là số chu kỳ lấp đầy pipeline; mỗi lần nhảy mất 2 chu kỳ vì 2 lệnh lấy nhầm bị flush (BEQ/JAL quyết định ở EX); mỗi load-use mất 1 chu kỳ stall.

| Chương trình | Lệnh | NOP | Chu kỳ | Stall | Nhảy | CPI | CPI có ích |
|---|---|---|---|---|---|---|---|
| sum_1_to_n | 45 | 0 | 69 | 0 | 10 | 1,53 | 1,53 |
| sum_1_to_100 | 405 | 0 | 609 | 0 | 100 | 1,50 | 1,50 |
| fibonacci | 65 | 0 | 85 | 0 | 8 | 1,31 | 1,31 |
| all_instr | 48 | 0 | 64 | 0 | 6 | 1,33 | 1,33 |
| hazard | 15 | 3 | 24 | 1 | 2 | 1,60 | 2,00 |
| sum_1_to_n (có NOP) | 98 | 53 | 122 | 0 | 10 | 1,24 | 2,71 |
| fibonacci (có NOP) | 125 | 60 | 145 | 0 | 8 | 1,16 | 2,23 |
| all_instr (có NOP) | 72 | 24 | 88 | 0 | 6 | 1,22 | 1,83 |

Nhận xét:

- **Forwarding, stall, flush giúp chạy nhanh hơn 1,4–1,8 lần** so với chèn NOP: sum 122 → 69 chu kỳ, fibonacci 145 → 85, all_instr 88 → 64. Phải so bằng CPI có ích: CPI thường của bản có NOP trông thấp hơn vì NOP cũng được đếm là lệnh.
- **Chi phí còn lại chủ yếu là rẽ nhánh.** Các chương trình này không có load-use; mỗi vòng lặp của sum có 4 lệnh nhưng mất 6 chu kỳ vì JAL quay lại bị flush 2 lệnh, nên CPI tiến về 6/4 = 1,5 khi chương trình đủ dài (sum_1_to_100). Muốn giảm thì phải quyết định rẽ nhánh sớm hơn (ở ID) hoặc đoán rẽ nhánh.
- Chương trình ngắn chịu thêm 4 chu kỳ lấp đầy pipeline, nên CPI của sum_1_to_n (1,53) cao hơn sum_1_to_100 (1,50).
- Mô phỏng chỉ đo được CPI. So với CPU tuần tự V1 (CPI = 1) cần thêm chu kỳ xung nhịp tối đa của cả hai bản từ báo cáo tổng hợp; thời gian chạy = số chu kỳ × chu kỳ xung nhịp.

## Mục tiêu của kiểm thử tích hợp

Kiểm thử đơn vị chứng minh **từng module** đúng. Kiểm thử tích hợp chứng minh phần mà các testbench đó không thấy được: **dây nối giữa các module** (đúng bit, đúng chiều, đúng tín hiệu) và **thời điểm** mỗi tín hiệu tới đúng tầng, đi cùng đúng lệnh của nó.

Sáu testbench đầu cố ý **không** nối forwarding, stall, flush, để xem riêng đường dữ liệu và đường điều khiển cơ bản. Khi có lỗi, biết ngay lỗi nằm ở đường nối hay ở phần hazard. Hai testbench cuối chạy trên `cpu_pipeline` thật, có đủ phần hazard.

| Testbench | Chứng minh rằng | Lỗi mà kiểm thử module không bắt được |
|---|---|---|
| `tb_fetch_block` | PC, Instruction Memory và IF/ID chạy cùng nhau: IF/ID nhận đúng cặp (PC, lệnh) của cùng một chu kỳ; redirect đổi PC đúng ở chu kỳ sau | PC và lệnh lệch nhau 1 chu kỳ; MUX chọn PC nối sai |
| `tb_decode_block` | Lệnh giải mã ở ID tới EX sau 2 cạnh lên, mang đúng toán hạng, immediate, rd và bit điều khiển **của chính nó**; ô trống bị xóa hết điều khiển | Trường lệnh cắt sai bit khi nối (`instr_D[19:15]`…); điều khiển của lệnh này đi cùng toán hạng của lệnh khác; quên chặn theo `valid_D` |
| `tb_execute_block` | ID/EX, `pipeline_execute` và EX/MEM nối đúng: kết quả ALU, dữ liệu SW, PC + 4 và quyết định nhảy tới tầng sau đúng chu kỳ; ô trống không nhảy | Tính đích nhảy bằng PC của tầng khác; dữ liệu SW lấy nhầm rs1 |
| `tb_mem_wb_block` | Ba nguồn ghi về (ALU, LW, PC + 4) đi đúng đường từ EX/MEM qua RAM, MEM/WB tới Register File; ô trống không ghi RAM, không ghi thanh ghi; x0 luôn bằng 0 | `result_src` chọn nhầm nguồn; dữ liệu LW lệch 1 chu kỳ so với rd |
| `tb_front_end_link` | Vòng điều khiển **EX → PC → IF → ID → EX** khép kín: lệnh nhảy ở EX đổi được dòng lệnh, và có đúng 2 lệnh lấy nhầm (cơ sở để thiết kế flush) | Vòng phản hồi nối sai hoặc lệch chu kỳ; số lệnh lấy nhầm khác 2 |
| `tb_back_end_link` | Vòng dữ liệu **EX → MEM → WB → Register File → ID** khép kín: kết quả ghi về đọc lại được ở ID; SW rồi LW cùng địa chỉ đúng; JAL ghi PC + 4 | Ghi về sai thanh ghi hoặc sai chu kỳ; khoảng cách tối thiểu giữa ghi và đọc khác 3 lệnh (cơ sở để thiết kế forwarding) |
| `tb_pipeline_pc` | Logic chọn PC **trong `cpu_pipeline` thật** theo đúng thứ tự ưu tiên reset > nhảy > stall > PC + 4 | Ưu tiên sai khi nhiều điều kiện xảy ra cùng lúc; ô trống ở EX vẫn nhảy |
| `tb_cpu_pipeline_hazards` | Forwarding, stall và flush **phối hợp đúng** trong CPU thật: chương trình không chèn NOP chạy ra kết quả đúng ISA, chỉ stall khi thật sự cần, lệnh sai đường không ghi gì | Từng khối hazard đúng riêng lẻ nhưng nối vào CPU sai, ví dụ chọn nhầm nguồn đưa vào `load_use_stall_unit` (`uses_rs1_D`, `uses_rs2_D`) |

Mỗi file testbench cũng ghi dòng **Mục tiêu** ở đầu file.

## Xử lý hazard

CPU có ba khối (xem `docs/pipeline_interface.md`):

- `forwarding_unit`: data hazard. Chuyển tiếp MEM → EX, WB → EX (ưu tiên MEM vì mới hơn), và WB → ID (Register File không đọc xuyên).
- `load_use_stall_unit`: LW ở EX mà lệnh ở ID đọc đúng thanh ghi LW ghi → giữ PC và IF/ID 1 chu kỳ, chèn ô trống vào EX. `cpu_pipeline.v` chỉ đưa vào các nguồn lệnh thực sự đọc (`uses_rs1_D`, `uses_rs2_D`) để tránh stall thừa.
- `control_flush_unit`: BEQ rẽ hoặc JAL ở EX → xóa IF/ID và ID/EX (2 lệnh lấy nhầm), PC nhận địa chỉ đích.

Vì vậy chương trình **không cần chèn NOP** nữa. Testbench kiểm phần này:

| Testbench | Nội dung |
|---|---|
| `tb/unit/tb_forwarding_unit` | Chọn nguồn 00/10/01 cho rs1, rs2; ưu tiên MEM; không lấy từ LW ở MEM, ô trống, lệnh không ghi, x0; JAL chuyển tiếp PC + 4; WB → ID |
| `tb/unit/tb_load_use_stall_unit` | Stall khi rs1/rs2 trùng rd của LW; không stall với x0, ô trống, lệnh ở EX không phải LW; nối với IF/ID, ID/EX qua 3 cạnh lên |
| `tb/unit/tb_control_flush_unit` | Bảng chân trị; nối với IF/ID, ID/EX: 2 lệnh lấy nhầm thành ô trống, lệnh ở địa chỉ đích vào ID |
| `tb/integration/tb_pipeline_pc` | Chọn PC: tuần tự, giữ khi stall, BEQ rẽ tới/lùi/không rẽ, JAL; redirect thắng stall; reset thắng redirect; lệnh ô trống không nhảy |
| `tb/integration/tb_cpu_pipeline_hazards` | Chạy `programs/cpu_pipeline_hazards.asm` (65 lệnh, không NOP). Mỗi chu kỳ kiểm PC tiếp theo, stall giữ ID và chèn ô trống, redirect xóa 2 tầng. Cuối cùng so cả 32 thanh ghi, RAM, **đúng 6 lần stall** và 7 lần nhảy. Có cả reset giữa lúc đang stall |
| `tb/system/tb_cpu_pipeline_hazard` | Chương trình ngắn `hazard.hex`, xem trên sóng: thanh ghi, RAM, `stall_F` (1 lần), `redirect_E` (2 lần trước halt), `forward_a_E` |

Các trường hợp trong `cpu_pipeline_hazards.asm`: forwarding MEM/WB cho rs1 và rs2, MEM và WB cùng ghi một thanh ghi, dữ liệu và địa chỉ SW được chuyển tiếp, load-use qua rs1 của lệnh tính toán, rs2 của R-type, dữ liệu (rs2) và địa chỉ (rs1) của SW, rs1 và rs2 của BEQ; không stall thừa với I-type (trường rs2 là immediate), JAL, LW ghi x0; BEQ rẽ và không rẽ, vòng lặp, JAL ghi thanh ghi liên kết, SW và lệnh ghi thanh ghi trên đường sai bị bỏ.

`tb_cpu_pipeline_hazard` chạy `hazard.hex`, chương trình cố ý không chèn NOP. Mở sóng và so với bảng (cũng có ở đầu file testbench):

| Trường hợp | Thanh ghi | Đúng ISA | Nếu thiếu | Xử lý bởi |
|---|---|---|---|---|
| Đọc sau ghi cách 1 lệnh | x2 | 6 | 1 | forwarding MEM → EX |
| Đọc sau ghi cách 2 lệnh | x3 | 6 | 1 | forwarding WB → EX |
| Đọc sau ghi cách 3 lệnh | x4 | 6 | 1 | forwarding WB → ID |
| 2 lệnh ngay sau JAL | x6, x7 | 0 | 1 | flush |
| Load-use cách 1 lệnh | x11 | 5 | 0 | stall + forwarding WB → EX |
| 2 lệnh ngay sau BEQ rẽ | x13, x14 | 0 | 1 | flush |

## Lưu ý về thiết kế

- `pipeline_execute.v` tự cài ALU riêng, không dùng `rtl/common/alu.v` và `mux2_1.v`. Hai module này chỉ có testbench unit chỉ tạo dạng sóng (`tb_alu`, `tb_mux2_1`), và lỗi trong chúng không ảnh hưởng CPU pipeline (chỉ ảnh hưởng bản V1).
- `valid_F` nối cố định mức 1, nhưng flush và stall tạo ra ô trống (`valid = 0`) bên trong pipeline. `tb_cpu_pipeline_hazards` kiểm rằng ô trống không ghi thanh ghi, không ghi RAM (SW và lệnh ghi thanh ghi trên đường sai).
- Một số đường trong `forwarding_unit` không bao giờ dùng tới trong CPU ghép, chỉ `tb_forwarding_unit` kiểm được: chuyển tiếp PC + 4 của JAL từ MEM/WB (2 lệnh sau JAL luôn bị flush) và chặn chuyển tiếp LW từ MEM (load-use stall đã đợi trước).
- Khi thêm cổng mới vào một module, biên dịch với `iverilog -Wportbind` để tìm testbench quên nối: cổng vào bị hở mang giá trị `z` và có thể chạy "đúng" một cách tình cờ.
- Bộ kiểm thử đã được thử bằng cách cố ý gài lỗi vào RTL:
  - Lần 1: 10 lỗi (SLT không dấu, target sai, nối nhầm dây thanh ghi pipeline, sai bit immediate, ghi x0, bỏ điều kiện valid, ghi RAM khi reset…). Lần này làm khi integration và system còn tự kiểm tra.
  - Lần 2: 25 lỗi trong phần hazard (đảo ưu tiên MEM/WB, bỏ WB → ID, so nhầm rs1/rs2, bỏ stall theo rs2 của R-type/BEQ hoặc rs1 của SW, stall thừa, không chèn ô trống, không xóa IF/ID hoặc ID/EX, stall thắng flush, PC không giữ, SW dùng dữ liệu chưa chuyển tiếp…). Mọi lỗi đều bị ít nhất một testbench tự kiểm tra phát hiện. Ba lỗi đầu tiên không bị phát hiện (bỏ stall theo rs2 của R-type, rs2 của BEQ, rs1 của SW) đã được bổ sung vào `cpu_pipeline_hazards.asm`.
  - Hai lần trên làm khi còn nhóm `tb/verification/` (14 testbench tự kiểm tra từng module, đã bỏ vào 12/2026). Thử lại sau khi bỏ, với 7 lỗi trong module: 4 lỗi **không còn testbench nào phát hiện**, kể cả khi so kết quả chương trình system với ISS: `imm_generator` sai bit 0 immediate của SW (mọi chương trình đều dùng offset chia hết cho 4), `alu.v` SLT không dấu (`alu.v` không nằm trong CPU pipeline), `pipe_ex_mem` reset không xóa `mem_write_M`, `register_file` cho ghi x0 (bị che vì `pipeline_writeback` cũng chặn ghi x0). Thêm 1 lỗi (`pipeline_execute` SRL thành dịch số học) chỉ thấy được khi đọc kỹ sóng của `all_instr`. Các lỗi còn lại (SLT không dấu trong `pipeline_execute`, `data_memory` ghi ở địa chỉ lệch) vẫn bị `tb_cpu_pipeline_hazards` và `tb_data_memory` phát hiện. Muốn bắt lại các lỗi trên thì cần bổ sung vào testbench unit của module tương ứng.
