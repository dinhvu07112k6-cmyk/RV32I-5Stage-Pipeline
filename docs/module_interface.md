# Giao diện các module dùng chung

Sáu module trong [rtl/common/](../rtl/common/) kết nối với CPU qua [giao diện pipeline](pipeline_interface.md).

## Quy ước chung

Dữ liệu, địa chỉ và mã lệnh rộng 32 bit. Bộ thanh ghi có 32 thanh ghi, mỗi thanh ghi rộng 32 bit. Chỉ số thanh ghi rộng 5 bit. Các module có cổng `rst` dùng reset đồng bộ mức cao tại cạnh lên của `clk`.

## PC – Bộ đếm chương trình (`pc`)

| Tên tín hiệu | Hướng | Độ rộng (bit) | Chức năng |
|---|---|---|---|
| `clk` | Đầu vào | 1 | Tín hiệu clock |
| `rst` | Đầu vào | 1 | Reset tích cực mức cao |
| `pc_next` | Đầu vào | 32 | Địa chỉ lệnh tiếp theo |
| `pc_out` | Đầu ra | 32 | Địa chỉ lệnh hiện tại |

**Chức năng:** Lưu địa chỉ lệnh hiện tại, cập nhật `pc_out` bằng `pc_next` tại cạnh lên của `clk`; reset đồng bộ đưa PC về 0.

## Control Unit – Bộ điều khiển (`control_unit`)

| Tên tín hiệu | Hướng | Độ rộng (bit) | Chức năng |
|---|---|---|---|
| `opcode` | Đầu vào | 7 | Xác định nhóm lệnh |
| `funct3` | Đầu vào | 3 | Phân biệt phép toán |
| `funct7` | Đầu vào | 7 | Phân biệt bổ sung phép toán |
| `reg_write` | Đầu ra | 1 | Cho phép ghi thanh ghi |
| `alu_src` | Đầu ra | 1 | Chọn toán hạng thứ hai của ALU |
| `alu_ctrl` | Đầu ra | 4 | Mã điều khiển ALU theo bảng bên dưới |
| `mem_read` | Đầu ra | 1 | Cho phép đọc bộ nhớ dữ liệu |
| `mem_write` | Đầu ra | 1 | Cho phép ghi bộ nhớ dữ liệu |
| `result_src` | Đầu ra | 2 | Chọn kết quả ALU (`00`), dữ liệu RAM (`01`) hoặc PC + 4 (`10`) |
| `branch` | Đầu ra | 1 | Nhận diện lệnh rẽ nhánh |
| `jump` | Đầu ra | 1 | Nhận diện lệnh nhảy |

**Chức năng:** Giải mã lệnh RV32I và tạo tín hiệu điều khiển các khối CPU. Sử dụng bảng mã `alu_ctrl` trong `pipeline_execute`.

**Bảng mã điều khiển ALU**

| `alu_ctrl` | Phép toán | Lệnh sử dụng |
|---|---|---|
| `0000` | Cộng (ADD) | ADD, ADDI, LW, SW |
| `0001` | Trừ (SUB) | SUB, BEQ |
| `0010` | AND | AND, ANDI |
| `0011` | OR | OR, ORI |
| `0100` | XOR | XOR |
| `0101` | So sánh nhỏ hơn có dấu (SLT) | SLT, SLTI |
| `0110` | Dịch trái logic (SLL) | SLL |
| `0111` | Dịch phải logic (SRL) | SRL |


## Immediate Generator (`imm_generator`)

| Tên tín hiệu | Hướng | Độ rộng (bit) | Chức năng |
|---|---|---|---|
| `instr` | Đầu vào | 32 | Mã lệnh từ Instruction Memory |
| `imm_ext` | Đầu ra | 32 | Giá trị immediate sau khi trích xuất và mở rộng dấu |

**Chức năng:** Giải mã immediate của các dạng I-type, S-type, B-type và J-type phục vụ 16 lệnh đã chọn. Trường `opcode` xác định cách ghép các bit immediate.


## Bộ nhớ lệnh (`instruction_memory`)

| **Tên tín hiệu** | **Hướng** | **Độ rộng (bit)** | **Chức năng** |
|---|---|---|---|
| `addr` | Đầu vào | 32 | Địa chỉ lệnh từ PC |
| `instr` | Đầu ra | 32 | Lệnh được đọc từ bộ nhớ |

**Clock/Reset:** Không sử dụng (đọc tổ hợp).

**Kết nối:** Nhận `pc_out` từ PC, đưa `instr` đến thanh ghi pipeline IF/ID.

## Bộ thanh ghi (`register_file`)

| **Tên tín hiệu** | **Hướng** | **Độ rộng (bit)** | **Chức năng** |
|---|---|---|---|
| `clk` | Đầu vào | 1 | Clock |
| `rst` | Đầu vào | 1 | Reset mức cao |
| `rs1` | Đầu vào | 5 | Địa chỉ thanh ghi nguồn thứ nhất |
| `rs2` | Đầu vào | 5 | Địa chỉ thanh ghi nguồn thứ hai |
| `rd` | Đầu vào | 5 | Địa chỉ thanh ghi đích |
| `write_data` | Đầu vào | 32 | Dữ liệu ghi vào thanh ghi |
| `reg_write` | Đầu vào | 1 | Cho phép ghi thanh ghi |
| `read_data1` | Đầu ra | 32 | Dữ liệu đọc từ thanh ghi nguồn thứ nhất |
| `read_data2` | Đầu ra | 32 | Dữ liệu đọc từ thanh ghi nguồn thứ hai |

**Clock/Reset:** Hai cổng đọc hoạt động tổ hợp. Tại cạnh lên, reset xóa bộ thanh ghi. Nếu không reset, chỉ ghi khi `reg_write = 1` và `rd ≠ 0`. Đọc x0 luôn trả về 0.

**Kết nối:** Nhận `rs1`, `rs2` từ lệnh ở giai đoạn ID; nhận `rd`, `write_data`, `reg_write` từ giai đoạn WB; đưa dữ liệu đọc đến ID/EX.

## Bộ nhớ dữ liệu (`data_memory`)

| **Tên tín hiệu** | **Hướng** | **Độ rộng (bit)** | **Chức năng** |
|---|---|---|---|
| `clk` | Đầu vào | 1 | Clock |
| `addr` | Đầu vào | 32 | Địa chỉ truy cập bộ nhớ |
| `write_data` | Đầu vào | 32 | Dữ liệu ghi vào bộ nhớ |
| `mem_read` | Đầu vào | 1 | Cho phép đọc bộ nhớ |
| `mem_write` | Đầu vào | 1 | Cho phép ghi bộ nhớ |
| `read_data` | Đầu ra | 32 | Dữ liệu đọc từ bộ nhớ |

Địa chỉ phải nằm trong phạm vi bộ nhớ và chia hết cho 4. Nếu địa chỉ sai, bộ nhớ trả về 0 khi đọc và bỏ qua yêu cầu ghi. Với địa chỉ hợp lệ, bộ nhớ đọc tổ hợp khi `mem_read = 1` và ghi tại cạnh lên khi `mem_write = 1`. Module không có cổng reset. Trong `cpu_pipeline`, tín hiệu reset chặn truy cập RAM mà vẫn giữ nội dung bộ nhớ.

**Kết nối:** Nhận địa chỉ từ kết quả ALU, nhận `mem_read`, `mem_write` từ tín hiệu điều khiển qua pipeline EX/MEM; đưa `read_data` đến MEM/WB.
