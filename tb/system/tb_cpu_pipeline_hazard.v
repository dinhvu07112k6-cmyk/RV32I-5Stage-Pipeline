`timescale 1ns/1ps

// Kiểm thử hệ thống: GHI NHẬN HÀNH VI HAZARD HIỆN TẠI của cpu_pipeline.
// Chương trình: programs/pipeline/hazard.hex - CỐ Ý không sắp lịch.
//
// CPU hiện chưa có forwarding, hazard unit (stall) và flush, nên:
// - Lệnh đọc thanh ghi cách lệnh ghi 1, 2 hoặc 3 lệnh nhận giá trị CŨ;
//   cách từ 4 lệnh trở lên mới nhận giá trị mới.
// - BEQ/JAL quyết định ở EX: 2 lệnh ngay sau lệnh rẽ vẫn được thực hiện.
// - SW rồi LW cùng địa chỉ ngay sau đó vẫn đúng (bộ nhớ truy cập theo thứ tự).
//
// Testbench này khóa lại hành vi đó để phát hiện thay đổi ngoài ý muốn.
// KHI NHÓM THÊM forwarding/stall/flush: kết quả sẽ khớp cột "đúng ISA" và cần
// cập nhật các giá trị mong đợi bên dưới (cột ISA đã ghi sẵn trong chú thích).
module tb_cpu_pipeline_hazard;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_hazard.vcd");
        $dumpvars(0, tb_cpu_pipeline_hazard);
    end
`endif

    localparam [31:0] HALT_PC     = 32'h50;
    localparam integer MAX_CYCLES = 500;

    reg clk, rst;
    wire [31:0] pc_F, instr_F, write_data_W;
    wire        valid_W, wb_write_en;
    wire [4:0]  rd_W;

    cpu_pipeline dut (
        .clk(clk), .rst(rst), .pc_F(pc_F), .instr_F(instr_F),
        .valid_W(valid_W), .rd_W(rd_W), .write_data_W(write_data_W), .wb_write_en(wb_write_en)
    );

    always #5 clk = ~clk;

    integer pass_count = 0;
    integer fail_count = 0;
    integer cycle, halt_cycle, i;
    integer isa_mismatch;

    task check(input [8*48-1:0] name, input [255:0] actual, input [255:0] expected);
        begin
            if (actual === expected) pass_count = pass_count + 1;
            else begin
                fail_count = fail_count + 1;
                if (fail_count <= 40)
                    $display("FAIL [t=%0t] %0s: thực tế=%0h, mong đợi=%0h", $time, name, actual, expected);
            end
        end
    endtask

    task report;
        begin
            $display("------------------------------------------------------------");
            if (fail_count == 0) $display("RESULT: PASS tb_cpu_pipeline_hazard (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_cpu_pipeline_hazard (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Kiểm tra giá trị pipeline hiện tại và in ra nếu khác kết quả đúng theo ISA.
    task check_reg(input [8*48-1:0] name, input [4:0] r, input [31:0] pipeline_value, input [31:0] isa_value);
        begin
            check(name, dut.u_rf.registers[r], pipeline_value);
            if (pipeline_value != isa_value) begin
                isa_mismatch = isa_mismatch + 1;
                $display("  hazard: x%0d = %0d (đúng theo ISA phải là %0d)", r, pipeline_value, isa_value);
            end
        end
    endtask

    always @(posedge clk) begin
        if (!rst) begin
            cycle = cycle + 1;
            #1;
            if (pc_F == HALT_PC && halt_cycle < 0) halt_cycle = cycle;
        end
    end

    initial begin
        clk = 0; rst = 1; cycle = 0; halt_cycle = -1; isa_mismatch = 0;
        #1 $readmemh("programs/pipeline/hazard.hex", dut.u_imem.memory);
        repeat (2) @(posedge clk);
        @(negedge clk); rst = 0;

        wait (halt_cycle >= 0 || cycle >= MAX_CYCLES);
        repeat (8) @(posedge clk);
        #1;
        check("toi duoc halt", halt_cycle >= 0, 1'b1);

        $display("Các thanh ghi bị hazard ảnh hưởng (hành vi hiện tại):");
        //        tên                                 reg  pipeline  ISA
        check_reg("x1 = 5",                            1,  5,        5);
        check_reg("RAW cach 1 lenh: x2 doc x1 cu",     2,  1,        6);
        check_reg("RAW cach 2 lenh: x3 doc x1 cu",     3,  1,        6);
        check_reg("RAW cach 3 lenh: x4 doc x1 cu",     4,  1,        6);
        check_reg("RAW cach 4 lenh: x5 doc x1 moi",    5,  6,        6);
        check_reg("khe 1 sau JAL van chay: x6",        6,  1,        0);
        check_reg("khe 2 sau JAL van chay: x7",        7,  1,        0);
        check_reg("lenh thu 3 sau JAL bi bo: x8",      8,  0,        0);
        check_reg("SW roi LW cung dia chi: x10",      10,  5,        5);
        check_reg("load-use cach 1: x11 doc x10 cu",  11,  0,        5);
        check_reg("load-use cach 4: x12 dung",        12,  5,        5);
        check_reg("khe 1 sau BEQ van chay: x13",      13,  1,        0);
        check_reg("khe 2 sau BEQ van chay: x14",      14,  1,        0);
        check_reg("lenh thu 3 sau BEQ bi bo: x15",    15,  0,        0);
        check("RAM[0] = 5", dut.u_dmem.memory[0], 32'd5);
        check("so thanh ghi khac ISA", isa_mismatch, 8);

        report;
    end

endmodule
