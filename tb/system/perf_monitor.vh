// perf_monitor: bộ đếm hiệu năng gắn vào cpu_pipeline (chỉ đo; testbench tự so số đo với mong đợi).
// Dùng: `include "tb/system/perf_monitor.vh" ở đầu file testbench, rồi một dòng `PERF_MONITOR(...).
// Đuôi .vh để script không chạy file này như một testbench.
//
// Đếm từ cạnh lên đầu tiên sau khi nhả reset tới khi chương trình xong, rồi bật done và in:
//   PERF <tên>: lenh=.. chu_ky=.. stall=.. nhay=.. CPI=.. IPC=..
// Chương trình "xong" khi:
//   STOP_LENH = 0 : lệnh halt (BEQ/JAL nhảy về chính nó) đi hết tới WB (all_instr, fibonacci, hazard)
//   STOP_LENH = N : đã có N lệnh hoàn thành ở WB (basic: 6 lệnh, không có halt)
//   lenh     số lệnh hoàn thành ở WB (valid_W), tính cả NOP và halt
//   chu_ky   số chu kỳ xung nhịp
//   stall    số chu kỳ stall load-use (stall_F)
//   nhay     số lần chuyển hướng PC: BEQ rẽ / JAL (redirect_E), không tính halt; mỗi lần mất 2 chu kỳ
//   CPI      chu_ky / lenh        IPC = lenh / chu_ky = 1 / CPI
// Luôn có: chu_ky = lenh + 4 (lấp đầy pipeline) + 2 * nhay + stall.
// Trên GTKWave: kéo perf.chu_ky, perf.lenh, perf.stall, perf.nhay, perf.done.
module perf_monitor #(parameter NAME = "cpu", parameter STOP_LENH = 0) (
    input wire        clk, rst,
    input wire        valid_W,                     // lệnh hoàn thành ở WB
    input wire        stall_F,
    input wire        redirect_E,
    input wire [31:0] pc_E, target_E,
    output reg        done
);
    integer chu_ky, lenh, stall, nhay, halt_wb;

    always @(posedge clk) begin
        if (rst) begin
            done = 0; chu_ky = 0; lenh = 0; stall = 0; nhay = 0; halt_wb = -1;
        end else if (!done) begin
            chu_ky = chu_ky + 1;
            if (valid_W) lenh = lenh + 1;
            if (stall_F) stall = stall + 1;
            if (redirect_E) begin
                if (target_E != pc_E) nhay = nhay + 1;
                else if (halt_wb < 0) halt_wb = chu_ky + 2;   // halt ở EX, còn MEM, WB
            end
            if ((STOP_LENH == 0 && chu_ky == halt_wb) || (STOP_LENH != 0 && lenh == STOP_LENH)) begin
                done = 1;
                $display("PERF %0s: lenh=%0d chu_ky=%0d stall=%0d nhay=%0d CPI=%0.2f IPC=%0.2f",
                         NAME, lenh, chu_ky, stall, nhay, 1.0 * chu_ky / lenh, 1.0 * lenh / chu_ky);
            end
        end
    end
endmodule

// Gắn perf_monitor tên INST vào CPU tên CPU (một dòng trong testbench):
//   `PERF_MONITOR(perf, "fibonacci", 0, dut)     dừng ở halt
//   `PERF_MONITOR(perf, "basic", 6, dut)         dừng sau 6 lệnh
// Chờ đo xong: wait (perf.done).
`define PERF_MONITOR(INST, NAME_STR, STOP, CPU) \
    perf_monitor #(.NAME(NAME_STR), .STOP_LENH(STOP)) INST ( \
        .clk(clk), .rst(rst), .valid_W(CPU.valid_W), .stall_F(CPU.stall_F), \
        .redirect_E(CPU.redirect_E), .pc_E(CPU.pc_E), .target_E(CPU.target_E), .done())
