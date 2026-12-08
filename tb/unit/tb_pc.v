`timescale 1ns / 1ns

module tb_pc;
    reg         clk;
    reg         rst;
    reg  [31:0] pc_next;
    wire [31:0] pc_out;

    // Ket noi voi module pc.v
    pc u_pc (
        .clk     (clk),
        .rst     (rst),
        .pc_next (pc_next),
        .pc_out  (pc_out)
    );

    // Tao xung nhip chu ky 10ns (5ns muc 0, 5ns muc 1)
    always #5 clk = ~clk;

    initial begin
        // Khai bao file luu dang song de mo tren GTKWave
        $dumpfile("pc_wave.vcd");
        $dumpvars(0, tb_pc);

        // Buoc 1: Khoi dong lai (rst = 1, pc_next = 8 -> ky vong pc_out = 0)
        clk     = 1'b0;
        rst     = 1'b1;
        pc_next = 32'd8;
        @(posedge clk); #1;
        $display("t=%2t | Buoc 1 (Reset)  | rst=%b pc_next=%2d -> pc_out=%2d", $time, rst, pc_next, pc_out);

        // Buoc 2: Cap nhat lenh tiep theo (rst = 0, pc_next = 4 -> ky vong pc_out = 4)
        @(negedge clk);
        rst     = 1'b0;
        pc_next = 32'd4;
        @(posedge clk); #1;
        $display("t=%2t | Buoc 2 (Normal) | rst=%b pc_next=%2d -> pc_out=%2d", $time, rst, pc_next, pc_out);

        // Buoc 3: Nhay sang dia chi khac (rst = 0, pc_next = 12 -> ky vong pc_out = 12)
        @(negedge clk);
        pc_next = 32'd12;
        @(posedge clk); #1;
        $display("t=%2t | Buoc 3 (Jump)   | rst=%b pc_next=%2d -> pc_out=%2d", $time, rst, pc_next, pc_out);

        // Giu them mot doan ngan de nhin ro gia tri 12 tren waveform roi ket thuc
        @(negedge clk); #4;
        $finish;
    end
endmodule