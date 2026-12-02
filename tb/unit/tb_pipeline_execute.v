module tb_pipeline_execute;
    reg         valid_E, alu_src_E, branch_E, jump_E;
    reg  [31:0] pc_E, rs1_value_E, rs2_value_E, imm_E;
    reg  [3:0]  alu_ctrl_E;

    wire [31:0] alu_result_E, store_data_E, pc_plus4_E, target_E;
    wire        redirect_E;

    pipeline_execute uut (
        .valid_E(valid_E),
        .alu_src_E(alu_src_E),
        .branch_E(branch_E),
        .jump_E(jump_E),
        .pc_E(pc_E),
        .rs1_value_E(rs1_value_E),
        .rs2_value_E(rs2_value_E),
        .imm_E(imm_E),
        .alu_ctrl_E(alu_ctrl_E),
        .alu_result_E(alu_result_E),
        .store_data_E(store_data_E),
        .pc_plus4_E(pc_plus4_E),
        .target_E(target_E),
        .redirect_E(redirect_E)
    );

    initial begin
        $dumpfile("pipeline_execute_wave.vcd");
        $dumpvars(0, tb_pipeline_execute);

        // Test 1: Lệnh ADD (10 + 20 = 30)
        valid_E = 1; alu_src_E = 0; branch_E = 0; jump_E = 0;
        pc_E = 32'h0000_0004; rs1_value_E = 32'd10; rs2_value_E = 32'd20; imm_E = 32'd0;
        alu_ctrl_E = 4'b0000; #10;

        // Test 2: Lệnh BEQ rẽ nhánh (15 - 15 = 0 -> redirect_E = 1, target = PC + Imm)
        valid_E = 1; alu_src_E = 0; branch_E = 1; jump_E = 0;
        pc_E = 32'h0000_0008; rs1_value_E = 32'd15; rs2_value_E = 32'd15; imm_E = 32'd12;
        alu_ctrl_E = 4'b0001; #10;

        $finish;
    end
endmodule