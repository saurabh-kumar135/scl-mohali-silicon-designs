// Smoke-test module for the Yosys MCP path (8-bit counter with enable). Expect ~8 flip-flops.
module smoke_counter (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    output reg  [7:0] q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)      q <= 8'd0;
        else if (en)     q <= q + 8'd1;
    end
endmodule
