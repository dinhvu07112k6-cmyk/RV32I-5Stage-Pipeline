# Kế hoạch kiểm thử CPU RV32I 5 tầng pipeline

Bản CPU tuần tự (V1) được lưu ở tag `v1-single-cycle`. Mọi kiểm thử dưới đây chạy trên `rtl/common/` và `rtl/pipeline/`.

## Cách chạy

```bash
./simulation/run_pipeline.sh                      # cả 3 nhóm
./simulation/run_pipeline.sh system               # một nhóm: verification | integration | system
./simulation/run_pipeline.sh --vcd verification   # verification cũng ghi dạng sóng
gtkwave simulation/vcd/tb_cpu_pipeline_sum.vcd    # mở dạng sóng
```

Trên Windows dùng `./simulation/run_pipeline.ps1` (tham số `-Groups`, `-Vcd`, `-IcarusBin`). Log nằm ở `simulation/logs/`.

- `tb/verification/`: testbench **tự kiểm tra**, kết thúc bằng một dòng `RESULT: PASS ...` hoặc `RESULT: FAIL ...`.
- `tb/integration/` và `tb/system/`: testbench **chỉ tạo dạng sóng**, viết ngắn nhất có thể (nối module, clock, đưa tín hiệu vào, `$dumpfile`). Luôn ghi `simulation/vcd/<tên>.vcd`; script báo `OK` nếu biên dịch và chạy được. Giá trị mong đợi ghi trong chú thích ở đầu mỗi file: mở sóng bằng GTKWave và so với chú thích.
- Thanh ghi và RAM là mảng, GTKWave chỉ thấy khi được ghi riêng từng phần tử (`$dumpvars(0, dut.u_rf.registers[i])`). Khi chạy, vvp in cảnh báo `VCD warning: array word ... will conflict with an escaped identifier`: bình thường, bỏ qua.

## Ba mức kiểm thử

| Mức | Thư mục | Testbench | Nội dung |
|---|---|---|---|
| Module và thanh ghi pipeline | `tb/verification/` | 14 file `*_full.v` | Từng module trong `rtl/common/` và `rtl/pipeline/`: trường hợp biên, quét toàn bộ, vector ngẫu nhiên so với mô hình tham chiếu. Thanh ghi pipeline: reset, giữ giữa chu kỳ, walking one qua từng bit, reset giữa lúc chạy. |
| Tích hợp từng khối | `tb/integration/` | `tb_fetch_block`, `tb_decode_block`, `tb_execute_block`, `tb_mem_wb_block` | IF, ID, EX, MEM + WB, mỗi khối gồm các module và thanh ghi tầng của nó, nối giống `cpu_pipeline.v`. |
| Tích hợp giữa các khối | `tb/integration/` | `tb_front_end_link`, `tb_back_end_link` | IF → ID → EX với vòng rẽ nhánh về PC; EX → MEM → WB → Register File → ID với vòng ghi về. |
| Hệ thống | `tb/system/` | `tb_cpu_pipeline_*` | Chạy chương trình trên `cpu_pipeline` tới lệnh `halt`; xem `pc_F`, 32 thanh ghi và 16 ô RAM đầu tiên trên sóng. |

Kiểm thử hệ thống:

| Testbench | Chương trình | Nội dung |
|---|---|---|
| `tb_cpu_pipeline_all_instr` | `programs/pipeline/all_instr.hex` | Đủ 16 lệnh V1, số âm, ghi x0, BEQ rẽ/không rẽ, rẽ tới/lùi, JAL, vòng lặp |
| `tb_cpu_pipeline_sum` | `programs/pipeline/sum_1_to_n.hex` | 1 + … + 10 = 55 |
| `tb_cpu_pipeline_fibonacci` | `programs/pipeline/fibonacci.hex` | 10 số Fibonacci trong RAM |
| `tb_cpu_pipeline_hazard` | `programs/pipeline/hazard.hex` | Hazard dữ liệu, load-use, hazard điều khiển (xem bên dưới) |

Giá trị mong đợi của các chương trình được tính bằng bộ mô phỏng tập lệnh (ISS), không lấy từ chính CPU. Số chu kỳ tới lệnh `halt` cũng khớp với ISS, nên kiểm tra luôn cả việc mỗi chu kỳ một lệnh và rẽ nhánh mất 2 chu kỳ.

## Quy tắc viết chương trình cho pipeline hiện tại

CPU chưa có forwarding, hazard unit (stall) và flush. BEQ/JAL quyết định ở tầng EX. Vì vậy:

1. **Phụ thuộc dữ liệu:** lệnh đọc một thanh ghi phải cách lệnh ghi thanh ghi đó ít nhất 3 lệnh. Nếu cần thì chèn NOP. Lý do: Register File ghi ở cạnh lên cuối tầng WB và không đọc xuyên, nên lệnh ở ID cùng chu kỳ vẫn đọc giá trị cũ.
2. **Rẽ nhánh / nhảy:** 2 lệnh ngay sau BEQ/JAL luôn được thực hiện, kể cả khi rẽ. Hãy đặt 2 NOP sau mỗi BEQ/JAL.
3. SW rồi LW cùng địa chỉ ngay sau đó vẫn đúng, không cần chèn NOP.

`tb_cpu_pipeline_hazard` chạy chương trình cố ý vi phạm hai quy tắc đầu. Chú thích ở đầu file có bảng giá trị "hiện tại" và "đúng ISA" của từng thanh ghi; 8 thanh ghi khác nhau giữa hai cột:

| Trường hợp | Thanh ghi | Hiện tại | Đúng ISA | Cần thêm |
|---|---|---|---|---|
| Đọc sau ghi cách 1–3 lệnh | x2, x3, x4 | 1 | 6 | forwarding |
| 2 lệnh ngay sau JAL | x6, x7 | 1 | 0 | flush |
| Load-use cách 1 lệnh | x11 | 0 | 5 | stall |
| 2 lệnh ngay sau BEQ rẽ | x13, x14 | 1 | 0 | flush |

CPU hiện tại khớp cột "Hiện tại". Khi nhóm làm xong forwarding, stall và flush, mọi thanh ghi trên sóng phải khớp cột "Đúng ISA". Nếu cách xử lý rẽ nhánh thay đổi số chu kỳ, có thể phải tăng thời gian chạy (`#... $finish`) trong các testbench hệ thống.

## Lưu ý về thiết kế

- `pipeline_execute.v` tự cài ALU riêng, không dùng `rtl/common/alu.v` và `mux2_1.v`. Lỗi trong `alu.v` chỉ được `tb_alu_full` phát hiện, không ảnh hưởng CPU pipeline.
- `valid_F` đang nối cố định mức 1. Vì vậy việc chặn tín hiệu điều khiển theo `valid_D` trong `cpu_pipeline.v` chưa quan sát được ở mức hệ thống, mà chỉ xem được ở `tb_decode_block`. Khi có flush/stall thì cần thêm kiểm thử hệ thống cho phần này.
- Bộ kiểm thử đã được thử bằng cách cố ý gài 10 lỗi vào RTL (SLT không dấu, target sai, nối nhầm dây thanh ghi pipeline, sai bit immediate, ghi x0, bỏ điều kiện valid, ghi RAM khi reset…). Mọi lỗi quan sát được đều bị ít nhất một testbench phát hiện. (Lần thử này làm khi integration và system còn tự kiểm tra; nay hai nhóm đó cần xem sóng để phát hiện lỗi.)
