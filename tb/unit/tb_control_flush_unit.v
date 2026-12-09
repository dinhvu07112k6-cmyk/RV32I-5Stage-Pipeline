`timescale 1ns/1ps

module tb_control_flush_unit;
    reg  redirect_E;
    wire flush_D;
    wire flush_E;

    // Ket noi voi module control_flush_unit.v
    control_flush_unit u_flush (
        .redirect_E (redirect_E),
        .flush_D    (flush_D),
        .flush_E    (flush_E)
    );

    initial begin
        // Khai bao file luu dang song de mo tren GTKWave
        $dumpfile("control_flush_unit_wave.vcd");
        $dumpvars(0, tb_control_flush_unit);

        // Buoc 1: Khong nhay (redirect_E = 0 -> ky vong flush_D = 0, flush_E = 0)
        redirect_E = 1'b0;
        #1;
        $display("t=%2t | Buoc 1 (Khong nhay) | redirect_E=%b -> flush_D=%b, flush_E=%b",
                 $time, redirect_E, flush_D, flush_E);
        #9;

        // Buoc 2: Co nhay (redirect_E = 1 -> ky vong flush_D = 1, flush_E = 1)
        redirect_E = 1'b1;
        #1;
        $display("t=%2t | Buoc 2 (Co nhay)    | redirect_E=%b -> flush_D=%b, flush_E=%b",
                 $time, redirect_E, flush_D, flush_E);
        #9;

        $finish;
    end
endmodule