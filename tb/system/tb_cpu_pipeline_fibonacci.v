`timescale 1ns/1ps

// Kiểm thử hệ thống CPU RV32I 5 tầng: ghi 10 số Fibonacci vào RAM.
// Chương trình: programs/pipeline/fibonacci.hex (SW qua con trỏ, LW đọc lại, BEQ, JAL).
// Mong đợi (từ ISS): RAM[0..36] = 0,1,1,2,3,5,8,13,21,34; x8 = 34, x9 = 5.
// Kiểm tra: 32 thanh ghi, vùng RAM, số chu kỳ tới halt, số lần ghi về, không có X.
module tb_cpu_pipeline_fibonacci;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_fibonacci.vcd");
        $dumpvars(0, tb_cpu_pipeline_fibonacci);
    end
`endif

    localparam [31:0] HALT_PC     = 32'h7c;
    localparam integer HALT_CYCLE = 140;   // số cạnh lên sau reset tới lúc lấy lệnh halt (từ ISS)
    localparam integer WB_EXPECT  = 39;   // số lần ghi Register File (khớp ISS)
    localparam integer MAX_CYCLES = 2000;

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
    integer cycle, wb_count, x_count, halt_cycle, i;
    reg [31:0] exp_reg [0:31];
    reg [31:0] exp_mem [0:15];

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
            if (fail_count == 0) $display("RESULT: PASS tb_cpu_pipeline_fibonacci (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_cpu_pipeline_fibonacci (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
            $finish;
        end
    endtask

    // Giám sát mỗi chu kỳ: đếm chu kỳ, đếm ghi về, phát hiện X ở đầu ra WB.
    always @(posedge clk) begin
        if (!rst) begin
            if (^{valid_W, wb_write_en} === 1'bx || (wb_write_en === 1'b1 && ^{rd_W, write_data_W} === 1'bx))
                x_count = x_count + 1;
            if (wb_write_en === 1'b1) begin
                wb_count = wb_count + 1;
`ifdef TRACE
                $display("[chu kỳ %0d] WB x%0d = %h", cycle, rd_W, write_data_W);
`endif
            end
            cycle = cycle + 1;
            #1;
            if (pc_F == HALT_PC && halt_cycle < 0) halt_cycle = cycle;
        end
    end

    initial begin
        clk = 0; rst = 1; cycle = 0; wb_count = 0; x_count = 0; halt_cycle = -1;
        for (i = 0; i < 32; i = i + 1) exp_reg[i] = 32'd0;
        for (i = 0; i < 16; i = i + 1) exp_mem[i] = 32'd0;
        exp_reg[1] = 32'h00000015;
        exp_reg[2] = 32'h00000022;
        exp_reg[4] = 32'h00000028;
        exp_reg[5] = 32'h00000028;
        exp_reg[7] = 32'h00000022;
        exp_reg[8] = 32'h00000022;
        exp_reg[9] = 32'h00000005;
        exp_mem[0] = 32'h00000000;
        exp_mem[1] = 32'h00000001;
        exp_mem[2] = 32'h00000001;
        exp_mem[3] = 32'h00000002;
        exp_mem[4] = 32'h00000003;
        exp_mem[5] = 32'h00000005;
        exp_mem[6] = 32'h00000008;
        exp_mem[7] = 32'h0000000d;
        exp_mem[8] = 32'h00000015;
        exp_mem[9] = 32'h00000022;

        #1 $readmemh("programs/pipeline/fibonacci.hex", dut.u_imem.memory);
        repeat (2) @(posedge clk);
        @(negedge clk); rst = 0;

        // Chạy tới khi lấy lệnh halt, thêm 8 chu kỳ để các lệnh trước halt ghi về hết.
        wait (halt_cycle >= 0 || cycle >= MAX_CYCLES);
        repeat (8) @(posedge clk);
        #1;

        check("toi duoc halt (khong treo)", halt_cycle >= 0, 1'b1);
        check("so chu ky toi halt (CPI = 1, re mat 2 chu ky)", halt_cycle, HALT_CYCLE);
        check("PC dang lap trong vong halt",
              (pc_F == HALT_PC) || (pc_F == HALT_PC + 4) || (pc_F == HALT_PC + 8), 1'b1);
        check("so lan ghi Register File", wb_count, WB_EXPECT);
        check("khong co X o dau ra WB", x_count, 0);
        for (i = 0; i < 32; i = i + 1)
            check("thanh ghi", {i[7:0], dut.u_rf.registers[i]}, {i[7:0], exp_reg[i]});
        for (i = 0; i < 16; i = i + 1)
            check("RAM", {i[7:0], dut.u_dmem.memory[i]}, {i[7:0], exp_mem[i]});

        report;
    end

endmodule
