// =============================================================================
// Testbench: tb_alu
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Directed self-checking testbench for 32-bit ALU covering all
//              mandatory operations and boundary edge cases:
//              ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND.
//              Edge cases: 0, 0xFFFFFFFF, 0x80000000, shift amounts 0/1/31,
//              SLT vs SLTU with negative operands, SUB overflow.
// =============================================================================

`timescale 1ns / 1ps

module tb_alu;

    reg  [31:0] a;
    reg  [31:0] b;
    reg  [3:0]  alu_ctrl;
    wire [31:0] result;
    wire        zero;

    integer pass_count = 0;
    integer fail_count = 0;

    alu dut (
        .a       (a),
        .b       (b),
        .alu_ctrl(alu_ctrl),
        .result  (result),
        .zero    (zero)
    );

    localparam ALU_ADD  = 4'b0000;
    localparam ALU_SUB  = 4'b0001;
    localparam ALU_SLL  = 4'b0010;
    localparam ALU_SLT  = 4'b0011;
    localparam ALU_SLTU = 4'b0100;
    localparam ALU_XOR  = 4'b0101;
    localparam ALU_SRL  = 4'b0110;
    localparam ALU_SRA  = 4'b0111;
    localparam ALU_OR   = 4'b1000;
    localparam ALU_AND  = 4'b1001;

    task check_alu;
        input [31:0] expected_res;
        input expected_zero;
        input [383:0] test_name;
        begin
            #1;
            if (result === expected_res && zero === expected_zero) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: res=0x%08h, zero=%0b", test_name, result, zero);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: expected res=0x%08h zero=%0b, got res=0x%08h zero=%0b",
                         test_name, expected_res, expected_zero, result, zero);
            end
        end
    endtask

    initial begin
        $display("=================================================================");
        $display("Starting Directed ALU Verification (tb_alu)");
        $display("=================================================================");

        // 1. ADD Tests
        a = 32'd10; b = 32'd25; alu_ctrl = ALU_ADD;
        check_alu(32'd35, 1'b0, "ADD Basic 10+25");

        a = 32'hFFFFFFFF; b = 32'd1; alu_ctrl = ALU_ADD;
        check_alu(32'h00000000, 1'b1, "ADD Wrap 0xFFFFFFFF+1");

        a = 32'h7FFFFFFF; b = 32'h7FFFFFFF; alu_ctrl = ALU_ADD;
        check_alu(32'hFFFFFFFE, 1'b0, "ADD Max Positive");

        // 2. SUB Tests (including zero and overflow)
        a = 32'd50; b = 32'd50; alu_ctrl = ALU_SUB;
        check_alu(32'd0, 1'b1, "SUB Equal 50-50");

        a = 32'd10; b = 32'd20; alu_ctrl = ALU_SUB;
        check_alu(32'hFFFFFFF6, 1'b0, "SUB Negative 10-20");

        a = 32'h80000000; b = 32'd1; alu_ctrl = ALU_SUB;
        check_alu(32'h7FFFFFFF, 1'b0, "SUB Overflow 0x80000000-1");

        // 3. SLL Tests (Shift amounts 0, 1, 31, masking)
        a = 32'h00000001; b = 32'd0; alu_ctrl = ALU_SLL;
        check_alu(32'h00000001, 1'b0, "SLL shamt 0");

        a = 32'h00000001; b = 32'd1; alu_ctrl = ALU_SLL;
        check_alu(32'h00000002, 1'b0, "SLL shamt 1");

        a = 32'h00000001; b = 32'd31; alu_ctrl = ALU_SLL;
        check_alu(32'h80000000, 1'b0, "SLL shamt 31");

        a = 32'h00000001; b = 32'd33; alu_ctrl = ALU_SLL; // 33 & 0x1F = 1
        check_alu(32'h00000002, 1'b0, "SLL shamt 33 masked to 1");

        // 4. SLT (Signed Less Than)
        a = 32'hFFFFFFFF; b = 32'd1; alu_ctrl = ALU_SLT; // -1 < 1 -> 1
        check_alu(32'd1, 1'b0, "SLT Signed -1 < 1");

        a = 32'd1; b = 32'hFFFFFFFF; alu_ctrl = ALU_SLT; // 1 < -1 -> 0
        check_alu(32'd0, 1'b1, "SLT Signed 1 < -1");

        a = 32'h80000000; b = 32'h7FFFFFFF; alu_ctrl = ALU_SLT; // Min int < Max int -> 1
        check_alu(32'd1, 1'b0, "SLT Min Int < Max Int");

        // 5. SLTU (Unsigned Less Than)
        a = 32'hFFFFFFFF; b = 32'd1; alu_ctrl = ALU_SLTU; // 0xFFFFFFFF < 1 -> 0
        check_alu(32'd0, 1'b1, "SLTU Unsigned Max < 1");

        a = 32'd1; b = 32'hFFFFFFFF; alu_ctrl = ALU_SLTU; // 1 < 0xFFFFFFFF -> 1
        check_alu(32'd1, 1'b0, "SLTU Unsigned 1 < Max");

        // 6. XOR Tests
        a = 32'hAAAAAAAA; b = 32'h55555555; alu_ctrl = ALU_XOR;
        check_alu(32'hFFFFFFFF, 1'b0, "XOR Alternating Bits");

        a = 32'h12345678; b = 32'h12345678; alu_ctrl = ALU_XOR;
        check_alu(32'h00000000, 1'b1, "XOR Self Identity");

        // 7. SRL Tests (Logical Shift Right, zero-fill)
        a = 32'h80000000; b = 32'd0; alu_ctrl = ALU_SRL;
        check_alu(32'h80000000, 1'b0, "SRL shamt 0");

        a = 32'h80000000; b = 32'd1; alu_ctrl = ALU_SRL;
        check_alu(32'h40000000, 1'b0, "SRL shamt 1");

        a = 32'h80000000; b = 32'd31; alu_ctrl = ALU_SRL;
        check_alu(32'h00000001, 1'b0, "SRL shamt 31");

        // 8. SRA Tests (Arithmetic Shift Right, sign-fill)
        a = 32'h80000000; b = 32'd1; alu_ctrl = ALU_SRA;
        check_alu(32'hC0000000, 1'b0, "SRA shamt 1 negative");

        a = 32'h80000000; b = 32'd31; alu_ctrl = ALU_SRA;
        check_alu(32'hFFFFFFFF, 1'b0, "SRA shamt 31 negative");

        a = 32'h70000000; b = 32'd4; alu_ctrl = ALU_SRA;
        check_alu(32'h07000000, 1'b0, "SRA shamt 4 positive");

        // 9. OR Tests
        a = 32'h0000FFFF; b = 32'hFFFF0000; alu_ctrl = ALU_OR;
        check_alu(32'hFFFFFFFF, 1'b0, "OR Full Mask");

        a = 32'd0; b = 32'd0; alu_ctrl = ALU_OR;
        check_alu(32'd0, 1'b1, "OR Zeroes");

        // 10. AND Tests
        a = 32'hF0F0F0F0; b = 32'h0F0F0F0F; alu_ctrl = ALU_AND;
        check_alu(32'h00000000, 1'b1, "AND Disjoint");

        a = 32'hFFFFFFFF; b = 32'h12345678; alu_ctrl = ALU_AND;
        check_alu(32'h12345678, 1'b0, "AND Mask");

        $display("-----------------------------------------------------------------");
        if (fail_count == 0)
            $display("TEST RESULT: PASS (Total tests: %0d, Passed: %0d, Failed: %0d)",
                     pass_count + fail_count, pass_count, fail_count);
        else
            $display("TEST RESULT: FAIL (Total tests: %0d, Passed: %0d, Failed: %0d)",
                     pass_count + fail_count, pass_count, fail_count);
        $display("=================================================================");
        $finish;
    end

endmodule
