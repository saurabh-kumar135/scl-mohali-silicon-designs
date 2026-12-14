`timescale 1ns/1ps

module tracer_top (
    input  wire       clk,
    input  wire       rst, // synchronous active-high reset
    input  wire       en,  // active-high counter enable
    output wire [5:0] q    // upper 6 bits of 8-bit counter: count[7:2]
);

    reg [7:0] count;

    // 8-bit free-running counter with synchronous reset and enable
    always @(posedge clk) begin
        if (rst) begin
            count <= 8'b0000_0000;
        end else if (en) begin
            count <= count + 8'd1;
        end
    end

    // Tap bits [7:2] for the 6-bit output bus
    assign q = count[7:2];

endmodule

