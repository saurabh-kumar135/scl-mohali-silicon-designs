// =============================================================================
// Testbench: tb_branch
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Directed self-checking testbench for RV32 branch logic unit.
//              Tests all 6 branch types (BEQ, BNE, BLT, BGE, BLTU, BGEU)
//              under taken and not-taken conditions, with strict signed
//              versus unsigned corner tests.
// =============================================================================

`timescale 1ns / 1ps

module tb_branch;

    reg  [2:0]  funct3;
    reg  [31:0] rdata1;
    reg  [31:0] rdata2;
    reg         is_branch;
    wire        branch_taken;

    integer pass_count = 0;
    integer fail_count = 0;

    branch_logic dut (
        .funct3      (funct3),
        .rdata1      (rdata1),
        .rdata2      (rdata2),
        .is_branch   (is_branch),
        .branch_taken(branch_taken)
    );

    localparam BR_BEQ  = 3'b000;
    localparam BR_BNE  = 3'b001;
    localparam BR_BLT  = 3'b100;
    localparam BR_BGE  = 3'b101;
    localparam BR_BLTU = 3'b110;
    localparam BR_BGEU = 3'b111;

    task check_branch;
        input expected_taken;
        input [383:0] test_name;
        begin
            #1;
            if (branch_taken === expected_taken) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: taken=%0b", test_name, branch_taken);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: expected taken=%0b, got taken=%0b",
                         test_name, expected_taken, branch_taken);
            end
        end
    endtask

    initial begin
        $display("=================================================================");
        $display("Starting Directed Branch Logic Verification (tb_branch)");
        $display("=================================================================");

        // 1. BEQ Tests
        is_branch = 1; funct3 = BR_BEQ;
        rdata1 = 32'd100; rdata2 = 32'd100; check_branch(1'b1, "BEQ Equal (Taken)");
        rdata1 = 32'd100; rdata2 = 32'd101; check_branch(1'b0, "BEQ Not Equal (Not Taken)");

        // 2. BNE Tests
        funct3 = BR_BNE;
        rdata1 = 32'd100; rdata2 = 32'd101; check_branch(1'b1, "BNE Not Equal (Taken)");
        rdata1 = 32'd100; rdata2 = 32'd100; check_branch(1'b0, "BNE Equal (Not Taken)");

        // 3. BLT Tests (Signed)
        funct3 = BR_BLT;
        rdata1 = 32'hFFFFFFFF; rdata2 = 32'd1; check_branch(1'b1, "BLT Signed -1 < 1 (Taken)");
        rdata1 = 32'd1; rdata2 = 32'hFFFFFFFF; check_branch(1'b0, "BLT Signed 1 < -1 (Not Taken)");
        rdata1 = 32'd10; rdata2 = 32'd10; check_branch(1'b0, "BLT Signed 10 < 10 (Not Taken)");
        rdata1 = 32'h80000000; rdata2 = 32'h7FFFFFFF; check_branch(1'b1, "BLT Min Int < Max Int (Taken)");

        // 4. BGE Tests (Signed)
        funct3 = BR_BGE;
        rdata1 = 32'd1; rdata2 = 32'hFFFFFFFF; check_branch(1'b1, "BGE Signed 1 >= -1 (Taken)");
        rdata1 = 32'hFFFFFFFF; rdata2 = 32'd1; check_branch(1'b0, "BGE Signed -1 >= 1 (Not Taken)");
        rdata1 = 32'd10; rdata2 = 32'd10; check_branch(1'b1, "BGE Signed Equal 10 >= 10 (Taken)");

        // 5. BLTU Tests (Unsigned)
        funct3 = BR_BLTU;
        rdata1 = 32'd1; rdata2 = 32'hFFFFFFFF; check_branch(1'b1, "BLTU Unsigned 1 < 0xFFFFFFFF (Taken)");
        rdata1 = 32'hFFFFFFFF; rdata2 = 32'd1; check_branch(1'b0, "BLTU Unsigned 0xFFFFFFFF < 1 (Not Taken)");
        rdata1 = 32'd50; rdata2 = 32'd50; check_branch(1'b0, "BLTU Unsigned 50 < 50 (Not Taken)");

        // 6. BGEU Tests (Unsigned)
        funct3 = BR_BGEU;
        rdata1 = 32'hFFFFFFFF; rdata2 = 32'd1; check_branch(1'b1, "BGEU Unsigned 0xFFFFFFFF >= 1 (Taken)");
        rdata1 = 32'd1; rdata2 = 32'hFFFFFFFF; check_branch(1'b0, "BGEU Unsigned 1 >= 0xFFFFFFFF (Not Taken)");
        rdata1 = 32'd50; rdata2 = 32'd50; check_branch(1'b1, "BGEU Unsigned Equal 50 >= 50 (Taken)");

        // 7. Branch suppression when is_branch is false
        is_branch = 0; funct3 = BR_BEQ;
        rdata1 = 32'd10; rdata2 = 32'd10; check_branch(1'b0, "is_branch=0 suppresses taken branch");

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
