
module mux2_1 (
    input  [31:0] in0,   // Ngõ vào 0 (khi sel = 0)
    input  [31:0] in1,   // Ngõ vào 1 (khi sel = 1)
    input         sel,   // Tín hiệu điều khiển lựa chọn
    output [31:0] out    // Kết quả đầu ra
);

    assign out = sel ? in1 : in0;

endmodule
