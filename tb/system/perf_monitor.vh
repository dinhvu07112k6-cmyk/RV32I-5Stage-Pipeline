// perf_monitor: bộ đếm hiệu năng cho testbench system (chỉ đo, không tự kết luận PASS/FAIL).
// Dùng: `include "tb/system/perf_monitor.vh" ở đầu file testbench, rồi nối vào các tín hiệu
// trong cpu_pipeline (xem tb_cpu_pipeline_sum.v). Đuôi .vh để script không chạy file này
// như một testbench.
//
// Đếm từ cạnh lên đầu tiên sau khi nhả reset tới khi lệnh halt (BEQ/JAL nhảy về chính nó)
// đi hết tới WB. Khi đó bật done và in một dòng:
//   PERF <tên>: lenh=.. nop=.. chu_ky=.. stall=.. nhay=.. CPI=.. CPI_co_ich=..
//   lenh        số lệnh hoàn thành ở WB (valid_W), tính cả NOP và halt
//   nop         số NOP (0x00000013) thật sự đi vào EX; NOP bị flush không tính
//   chu_ky      số chu kỳ
//   stall       số chu kỳ stall load-use (stall_F)
//   nhay        số lần BEQ rẽ / JAL (redirect_E), không tính halt; mỗi lần mất 2 chu kỳ
//   CPI         chu_ky / lenh
//   CPI_co_ich  chu_ky / (lenh - nop): NOP không làm việc có ích nên không tính là lệnh
// Luôn có: chu_ky = lenh + 4 (lấp đầy pipeline) + 2 * nhay + stall.
// Trên GTKWave: kéo perf.chu_ky, perf.lenh, perf.stall, perf.nhay, perf.done.
module perf_monitor #(parameter NAME = "cpu") (
    input wire        clk, rst,
    input wire        valid_D, stall_D, flush_E,   // lệnh ở ID có đi tiếp sang EX không
    input wire [31:0] instr_D,
    input wire        valid_W,                     // lệnh hoàn thành ở WB
    input wire        stall_F,
    input wire        redirect_E,
    input wire [31:0] pc_E, target_E,
    output reg        done
);
    integer chu_ky, lenh, nop, stall, nhay, halt_wb;

    always @(posedge clk) begin
        if (rst) begin
            done = 0; chu_ky = 0; lenh = 0; nop = 0; stall = 0; nhay = 0; halt_wb = -1;
        end else if (!done) begin
            chu_ky = chu_ky + 1;
            if (valid_W) lenh = lenh + 1;
            if (valid_D && !stall_D && !flush_E && instr_D == 32'h00000013) nop = nop + 1;
            if (stall_F) stall = stall + 1;
            if (redirect_E) begin
                if (target_E != pc_E) nhay = nhay + 1;
                else if (halt_wb < 0) halt_wb = chu_ky + 2;   // halt ở EX, còn MEM, WB
            end
            if (chu_ky == halt_wb) begin
                done = 1;
                $display("PERF %0s: lenh=%0d nop=%0d chu_ky=%0d stall=%0d nhay=%0d CPI=%0.2f CPI_co_ich=%0.2f",
                         NAME, lenh, nop, chu_ky, stall, nhay,
                         1.0 * chu_ky / lenh, 1.0 * chu_ky / (lenh - nop));
            end
        end
    end
endmodule

// Gắn perf_monitor tên INST vào CPU tên CPU (một dòng trong testbench):
//   `PERF_MONITOR(perf, "sum_1_to_n", dut)
// Chờ đo xong: wait (perf.done).
`define PERF_MONITOR(INST, NAME_STR, CPU) \
    perf_monitor #(.NAME(NAME_STR)) INST ( \
        .clk(clk), .rst(rst), \
        .valid_D(CPU.valid_D), .stall_D(CPU.stall_D), .flush_E(CPU.flush_E), .instr_D(CPU.instr_D), \
        .valid_W(CPU.valid_W), .stall_F(CPU.stall_F), \
        .redirect_E(CPU.redirect_E), .pc_E(CPU.pc_E), .target_E(CPU.target_E), .done())
