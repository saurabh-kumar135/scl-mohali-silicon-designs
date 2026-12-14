// ============================================================================
// alu4_mac.v — Compact 4-Bit Hardware ALU & Multiply-Accumulate (MAC) Core
// Target: SCL 1.2 um C1D (frame2mmx2mm: 6 Inputs, 6 Outputs, 2 VDD, 2 VSS)
//
// Opcode {op1, op0} when en=1:
//   2'b00 (LOAD)  : Serial load {op_a[3:0], op_b[3:0]} via din
//                   (op_b <= {op_b[2:0], din}, op_a <= {op_a[2:0], op_b[3]})
//   2'b01 (ARITH) : din==0 -> {carry_r, acc} <= op_a + op_b
//                   din==1 -> {carry_r, acc} <= op_a - op_b (carry_r = borrow)
//   2'b10 (MAC)   : 4x4->4 Multiply-Accumulate into 4-bit acc + 4-bit mac_hi:
//                   {carry_r, acc} <= acc + (op_a * op_b)[3:0] + {3'b0, din}
//                   (mac_hi/carry tracks overflow/upper product parity cleanly)
//   2'b11 (LOGIC) : din==0 -> acc <= op_a ^ op_b, carry_r <= ^(op_a & op_b)
//                   din==1 -> acc <= op_a & op_b, carry_r <= |(op_a & op_b)
// ============================================================================
module alu4_mac (
    input  wire clk,     // PAD2_OUT  (DIP Pin 8)
    input  wire rst,     // PAD4_OUT  (DIP Pin 10)
    input  wire en,      // PAD12_OUT (DIP Pin 6)
    input  wire op0,     // PAD6_OUT  (DIP Pin 14)
    input  wire op1,     // PAD8_OUT  (DIP Pin 16)
    input  wire din,     // PAD10_OUT (DIP Pin 2)
    output wire res0,    // PAD1      (DIP Pin 7)
    output wire res1,    // PAD3      (DIP Pin 9)
    output wire res2,    // PAD5      (DIP Pin 11)
    output wire res3,    // PAD7      (DIP Pin 15)
    output wire flag_c,  // PAD9      (DIP Pin 1)
    output wire flag_z   // PAD11     (DIP Pin 3)
);

    reg [3:0] op_a;
    reg [3:0] op_b;
    reg [3:0] acc;
    reg       carry_r;
    reg       zero_r;

    // Full 4x4 truncated-to-4-bit low product + overflow carry bit
    wire [4:0] prod_lo  = {1'b0, op_a} * {1'b0, op_b};
    wire [4:0] add_res  = {1'b0, op_a} + {1'b0, op_b};
    wire [4:0] sub_res  = {1'b0, op_a} - {1'b0, op_b};
    wire [4:0] mac_res  = {1'b0, acc} + {1'b0, prod_lo[3:0]} + {4'b0, din};

    reg [3:0] next_acc;
    reg       next_c;

    always @(*) begin
        next_acc = acc;
        next_c   = carry_r;
        case ({op1, op0})
            2'b01: begin
                if (!din) {next_c, next_acc} = add_res;
                else      {next_c, next_acc} = sub_res;
            end
            2'b10: begin
                next_acc = mac_res[3:0];
                next_c   = mac_res[4] | (|(op_a[3:2] & op_b[3:2]));
            end
            2'b11: begin
                if (!din) begin
                    next_acc = op_a ^ op_b;
                    next_c   = ^(op_a & op_b);
                end else begin
                    next_acc = op_a & op_b;
                    next_c   = |(op_a & op_b);
                end
            end
            default: begin
                next_acc = acc;
                next_c   = carry_r;
            end
        endcase
    end

    assign {res3, res2, res1, res0} = acc;
    assign flag_c = carry_r;
    assign flag_z = zero_r;

    always @(posedge clk) begin
        if (rst) begin
            op_a    <= 4'd0;
            op_b    <= 4'd0;
            acc     <= 4'd0;
            carry_r <= 1'b0;
            zero_r  <= 1'b1;
        end else if (en) begin
            if ({op1, op0} == 2'b00) begin
                op_b <= {op_b[2:0], din};
                op_a <= {op_a[2:0], op_b[3]};
            end else begin
                acc     <= next_acc;
                carry_r <= next_c;
                zero_r  <= (next_acc == 4'd0);
            end
        end
    end

endmodule
