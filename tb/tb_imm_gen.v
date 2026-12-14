// =============================================================================
// Testbench: tb_imm_gen
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Directed self-checking testbench for RV32 Immediate Generator.
//              Verifies sign-extension and field scrambling for I, S, B, U, J
//              formats against hand-computed reference vectors.
// =============================================================================

`timescale 1ns / 1ps

module tb_imm_gen;

    reg  [31:0] instr;
    reg  [2:0]  imm_src;
    wire [31:0] imm;

    integer pass_count = 0;
    integer fail_count = 0;

    imm_gen dut (
        .instr  (instr),
        .imm_src(imm_src),
        .imm    (imm)
    );

    localparam IMM_I = 3'b000;
    localparam IMM_S = 3'b001;
    localparam IMM_B = 3'b010;
    localparam IMM_U = 3'b011;
    localparam IMM_J = 3'b100;

    task check_imm;
        input [31:0] expected_imm;
        input [383:0] test_name;
        begin
            #1;
            if (imm === expected_imm) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: imm=0x%08h (%0d)", test_name, imm, $signed(imm));
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: expected 0x%08h (%0d), got 0x%08h (%0d)",
                         test_name, expected_imm, $signed(expected_imm), imm, $signed(imm));
            end
        end
    endtask

    initial begin
        $display("=================================================================");
        $display("Starting Directed Immediate Generator Verification (tb_imm_gen)");
        $display("=================================================================");

        // 1. I-type Tests (instr[31:20])
        // Positive: imm = 42 (0x02A) -> instr = 0x02A00013 (addi x0, x0, 42)
        instr = 32'h02A00013; imm_src = IMM_I;
        check_imm(32'h0000002A, "I-type Positive (+42)");

        // Negative: imm = -1 (0xFFF) -> instr = 0xFFF00013 (addi x0, x0, -1)
        instr = 32'hFFF00013; imm_src = IMM_I;
        check_imm(32'hFFFFFFFF, "I-type Negative (-1)");

        // Min negative 12-bit: -2048 (0x800) -> 0x80000013
        instr = 32'h80000013; imm_src = IMM_I;
        check_imm(32'hFFFFF800, "I-type Min Negative (-2048)");

        // 2. S-type Tests (instr[31:25], instr[11:7])
        // Positive: imm = +60 (0x03C) -> imm[11:5]=0000001, imm[4:0]=11100
        // instr[31:25]=7'b0000001, instr[11:7]=5'b11100
        instr = {7'b0000001, 5'b00000, 5'b00000, 3'b010, 5'b11100, 7'b0100011};
        imm_src = IMM_S;
        check_imm(32'h0000003C, "S-type Positive (+60)");

        // Negative: imm = -4 (0xFFC) -> imm[11:5]=1111111, imm[4:0]=11100
        instr = {7'b1111111, 5'b00000, 5'b00000, 3'b010, 5'b11100, 7'b0100011};
        imm_src = IMM_S;
        check_imm(32'hFFFFFFFC, "S-type Negative (-4)");

        // 3. B-type Tests (instr[31], instr[7], instr[30:25], instr[11:8], 1'b0)
        // Positive branch offset: +16 (0x010)
        // offset[12]=0, offset[11]=0, offset[10:5]=000000, offset[4:1]=1000, offset[0]=0
        // instr[31]=0, instr[7]=0, instr[30:25]=000000, instr[11:8]=1000
        instr = {1'b0, 6'b000000, 5'b00000, 5'b00000, 3'b000, 4'b1000, 1'b0, 7'b1100011};
        imm_src = IMM_B;
        check_imm(32'h00000010, "B-type Forward (+16)");

        // Negative branch offset: -8 (0xFFFFFFF8)
        // offset 13-bit: 1_1111_1111_1000 (-8)
        // bit 12=1, bit 11=1, bit[10:5]=111111, bit[4:1]=1100
        // instr[31]=1, instr[7]=1, instr[30:25]=111111, instr[11:8]=1100
        instr = {1'b1, 6'b111111, 5'b00000, 5'b00000, 3'b000, 4'b1100, 1'b1, 7'b1100011};
        imm_src = IMM_B;
        check_imm(32'hFFFFFFF8, "B-type Backward (-8)");

        // 4. U-type Tests (instr[31:12], 12'b0)
        // LUI: 0x12345000 -> instr[31:12] = 0x12345
        instr = {20'h12345, 5'b00001, 7'b0110111};
        imm_src = IMM_U;
        check_imm(32'h12345000, "U-type Upper Immediate");

        // 5. J-type Tests (instr[31], instr[19:12], instr[20], instr[30:21], 1'b0)
        // Positive JAL offset: +2048 (0x00000800)
        // 21-bit offset: bit20=0, bit[19:12]=00000000, bit11=1, bit[10:1]=0000000000
        // instr[31]=0, instr[19:12]=8'b00000000, instr[20]=1'b1, instr[30:21]=10'b0000000000
        instr = {1'b0, 10'b0000000000, 1'b1, 8'b00000000, 5'b00001, 7'b1101111};
        imm_src = IMM_J;
        check_imm(32'h00000800, "J-type Positive (+2048)");

        // Negative JAL offset: -4 (0xFFFFFFFC)
        // 21-bit offset: -4 -> 1_1111_1111_1111_1111_1100
        // bit 20=1, bit[19:12]=11111111, bit 11=1, bit[10:1]=1111111110
        // instr[31]=1, instr[19:12]=8'hFF, instr[20]=1, instr[30:21]=10'b1111111110
        instr = {1'b1, 10'b1111111110, 1'b1, 8'hFF, 5'b00001, 7'b1101111};
        imm_src = IMM_J;
        check_imm(32'hFFFFFFFC, "J-type Negative (-4)");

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
