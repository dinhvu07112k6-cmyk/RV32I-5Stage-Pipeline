`timescale 1ns/1ps

// Kiểm thử hệ thống CPU RV32I 5 tầng (rtl/pipeline/cpu_pipeline.v).
// Chương trình: programs/pipeline/all_instr.hex - đủ 16 lệnh V1:
//   ADD SUB AND OR XOR SLT SLL SRL ADDI ANDI ORI SLTI LW SW BEQ JAL,
//   gồm số âm, dịch logic, ghi x0, offset âm, BEQ rẽ/không rẽ, rẽ tới/lùi,
//   JAL có địa chỉ trở về, vòng lặp 3 lần.
// Chương trình đã sắp lịch cho pipeline chưa có forwarding/flush.
// Giá trị mong đợi lấy từ bộ mô phỏng tập lệnh (ISS) chạy cùng chương trình.
// Kiểm tra: 32 thanh ghi, vùng RAM, số chu kỳ tới halt, số lần ghi về, không có X.
module tb_cpu_pipeline_all_instr;

    // Ghi dạng sóng khi chạy script với --vcd (biên dịch với -DVCD).
`ifdef VCD
    initial begin
        $dumpfile("simulation/vcd/tb_cpu_pipeline_all_instr.vcd");
        $dumpvars(0, tb_cpu_pipeline_all_instr);
    end
`endif

    localparam [31:0] HALT_PC     = 32'h108;
    localparam integer HALT_CYCLE = 83;   // số cạnh lên sau reset tới lúc lấy lệnh halt (từ ISS)
    localparam integer WB_EXPECT  = 33;   // số lần ghi Register File (khớp ISS)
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
            if (fail_count == 0) $display("RESULT: PASS tb_cpu_pipeline_all_instr (%0d kiểm tra)", pass_count);
            else $display("RESULT: FAIL tb_cpu_pipeline_all_instr (%0d lỗi / %0d kiểm tra)", fail_count, pass_count + fail_count);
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
        exp_reg[1]  = 32'h0000000a; exp_reg[2]  = 32'hfffffffd; exp_reg[3]  = 32'h000000f0;
        exp_reg[4]  = 32'h00000004; exp_reg[5]  = 32'h00000007; exp_reg[6]  = 32'h0000000d;
        exp_reg[8]  = 32'h000000fa; exp_reg[9]  = 32'hffffff0d; exp_reg[10] = 32'h00000001;
        exp_reg[12] = 32'h000000a0; exp_reg[13] = 32'h0fffffff; exp_reg[14] = 32'h00000030;
        exp_reg[15] = 32'hfffffffa; exp_reg[16] = 32'h00000001; exp_reg[18] = 32'h000000f0;
        exp_reg[19] = 32'hfffffffd; exp_reg[20] = 32'h0000000d; exp_reg[21] = 32'h00000001;
        exp_reg[24] = 32'h0000008c; exp_reg[25] = 32'h0000004d; exp_reg[26] = 32'h000000d9;
        exp_reg[28] = 32'h0000000f; exp_reg[29] = 32'h00000063;
        exp_mem[0] = 32'h0000000d; exp_mem[1] = 32'h000000f0; exp_mem[2] = 32'hfffffffd;
        exp_mem[4] = 32'h0000000f; exp_mem[5] = 32'h000000d9;

        #1 $readmemh("programs/pipeline/all_instr.hex", dut.u_imem.memory);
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
