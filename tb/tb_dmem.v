// =============================================================================
// Testbench: tb_dmem
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 002)
// Description: Unit testbench for data_memory.v:
//              - SB at byte offsets 0, 1, 2, 3 (confirm other bytes unchanged)
//              - SH at halfword offsets 0 and 2
//              - SW (full word write)
//              - LB / LBU / LH / LHU at all legal offsets (sign bit set & clear)
//              - Verification of read timing: re asserted, rdata sampled on
//                subsequent cycle as in S_WRITEBACK.
// Style: Self-checking, print PASS/FAIL per check and final summary line.
// =============================================================================

`timescale 1ns / 1ps

module tb_dmem;

    reg         clk;
    reg         rst;
    reg  [31:0] addr;
    reg  [31:0] wdata;
    reg         we;
    reg         re;
    reg  [2:0]  funct3;
    wire [31:0] rdata;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;

    // Instantiate Data Memory
    data_memory #(
        .DEPTH(64)
    ) dut (
        .clk   (clk),
        .rst   (rst),
        .addr  (addr),
        .wdata (wdata),
        .we    (we),
        .re    (re),
        .funct3(funct3),
        .rdata (rdata)
    );

    // 100 MHz clock
    always #5 clk = ~clk;

    // Check helper with 48-char test name
    task check_read;
        input [31:0] expected_data;
        input [383:0] test_name;
        begin
            if (rdata === expected_data) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: rdata=0x%08h (%0d)", test_name, rdata, $signed(rdata));
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: expected 0x%08h (%0d), got 0x%08h (%0d)",
                         test_name, expected_data, $signed(expected_data), rdata, $signed(rdata));
            end
        end
    endtask

    // Write task
    task do_write;
        input [31:0] wr_addr;
        input [31:0] wr_data;
        input [2:0]  wr_funct3;
        begin
            @(posedge clk);
            addr   = wr_addr;
            wdata  = wr_data;
            funct3 = wr_funct3;
            we     = 1'b1;
            re     = 1'b0;
            @(posedge clk);
            #1;
            we     = 1'b0;
        end
    endtask

    // Read task matching multi-cycle S_MEM -> S_WRITEBACK timing
    task do_read;
        input [31:0] rd_addr;
        input [2:0]  rd_funct3;
        input [31:0] expected_data;
        input [383:0] test_name;
        begin
            @(posedge clk);
            addr   = rd_addr;
            funct3 = rd_funct3;
            re     = 1'b1;
            we     = 1'b0;
            @(posedge clk); // Read register samples memory on clock edge
            #1;
            re     = 1'b0;
            check_read(expected_data, test_name);
        end
    endtask

    initial begin
        clk    = 0;
        rst    = 1;
        addr   = 0;
        wdata  = 0;
        we     = 0;
        re     = 0;
        funct3 = 0;

        $display("=================================================================");
        $display("Starting Unit Verification of data_memory (tb_dmem)");
        $display("=================================================================");

        repeat (4) @(posedge clk);
        #1;
        rst = 0;

        // -------------------------------------------------------------
        // Test 1: Full-Word SW and LW
        // -------------------------------------------------------------
        do_write(32'h00000000, 32'hA5A5A5A5, 3'b010); // SW at word 0
        do_read (32'h00000000, 3'b010, 32'hA5A5A5A5, "SW and LW full-word verification");

        // -------------------------------------------------------------
        // Test 2: SB at byte offsets 0, 1, 2, 3 (confirm others unchanged)
        // -------------------------------------------------------------
        // Initialize word 1 (addr 0x04) with 0x00000000
        do_write(32'h00000004, 32'h00000000, 3'b010);
        
        // Write byte 0 = 0x11
        do_write(32'h00000004, 32'h00000011, 3'b000);
        do_read (32'h00000004, 3'b010, 32'h00000011, "SB byte 0: other bytes 0");

        // Write byte 1 = 0x22
        do_write(32'h00000005, 32'h00000022, 3'b000);
        do_read (32'h00000004, 3'b010, 32'h00002211, "SB byte 1: bytes 0,1 preserved");

        // Write byte 2 = 0x33
        do_write(32'h00000006, 32'h00000033, 3'b000);
        do_read (32'h00000004, 3'b010, 32'h00332211, "SB byte 2: bytes 0,1,2 preserved");

        // Write byte 3 = 0x44
        do_write(32'h00000007, 32'h00000044, 3'b000);
        do_read (32'h00000004, 3'b010, 32'h44332211, "SB byte 3: full word assembled");

        // -------------------------------------------------------------
        // Test 3: SH at halfword offsets 0 and 2
        // -------------------------------------------------------------
        // Initialize word 2 (addr 0x08) with 0x00000000
        do_write(32'h00000008, 32'h00000000, 3'b010);

        // SH at offset 0 = 0x55AA
        do_write(32'h00000008, 32'h000055AA, 3'b001);
        do_read (32'h00000008, 3'b010, 32'h000055AA, "SH offset 0: upper halfword unchanged");

        // SH at offset 2 = 0xCC33
        do_write(32'h0000000A, 32'h0000CC33, 3'b001);
        do_read (32'h00000008, 3'b010, 32'hCC3355AA, "SH offset 2: both halfwords assembled");

        // -------------------------------------------------------------
        // Test 4: LB vs LBU with Sign Bit Clear vs Set
        // -------------------------------------------------------------
        // Write pattern into word 3 (addr 0x0C):
        // byte 0 = 0x7F (sign bit 0, +127)
        // byte 1 = 0x80 (sign bit 1, -128)
        // byte 2 = 0x01 (sign bit 0, +1)
        // byte 3 = 0xFE (sign bit 1, -2)
        do_write(32'h0000000C, 32'hFE01807F, 3'b010);

        // LB byte 0 (0x7F): positive sign extension -> 0x0000007F
        do_read(32'h0000000C, 3'b000, 32'h0000007F, "LB byte 0 (sign bit 0): +127");
        // LBU byte 0 (0x7F): zero extension -> 0x0000007F
        do_read(32'h0000000C, 3'b100, 32'h0000007F, "LBU byte 0 (sign bit 0): 0x7F");

        // LB byte 1 (0x80): negative sign extension -> 0xFFFFFF80 (-128)
        do_read(32'h0000000D, 3'b000, 32'hFFFFFF80, "LB byte 1 (sign bit 1): -128");
        // LBU byte 1 (0x80): zero extension -> 0x00000080 (+128)
        do_read(32'h0000000D, 3'b100, 32'h00000080, "LBU byte 1 (sign bit 1): 0x80");

        // LB byte 2 (0x01): positive sign extension -> 0x00000001
        do_read(32'h0000000E, 3'b000, 32'h00000001, "LB byte 2 (sign bit 0): +1");
        // LBU byte 2 (0x01): zero extension -> 0x00000001
        do_read(32'h0000000E, 3'b100, 32'h00000001, "LBU byte 2 (sign bit 0): 0x01");

        // LB byte 3 (0xFE): negative sign extension -> 0xFFFFFFFE (-2)
        do_read(32'h0000000F, 3'b000, 32'hFFFFFFFE, "LB byte 3 (sign bit 1): -2");
        // LBU byte 3 (0xFE): zero extension -> 0x000000FE (+254)
        do_read(32'h0000000F, 3'b100, 32'h000000FE, "LBU byte 3 (sign bit 1): 0xFE");

        // -------------------------------------------------------------
        // Test 5: LH vs LHU with Sign Bit Clear vs Set
        // -------------------------------------------------------------
        // Write pattern into word 4 (addr 0x10):
        // halfword 0 = 0x7FFF (sign bit 0, +32767)
        // halfword 2 = 0x8001 (sign bit 1, -32767)
        do_write(32'h00000010, 32'h80017FFF, 3'b010);

        // LH offset 0 (0x7FFF): positive sign extension -> 0x00007FFF
        do_read(32'h00000010, 3'b001, 32'h00007FFF, "LH offset 0 (sign bit 0): +32767");
        // LHU offset 0 (0x7FFF): zero extension -> 0x00007FFF
        do_read(32'h00000010, 3'b101, 32'h00007FFF, "LHU offset 0 (sign bit 0): 0x7FFF");

        // LH offset 2 (0x8001): negative sign extension -> 0xFFFF8001 (-32767)
        do_read(32'h00000012, 3'b001, 32'hFFFF8001, "LH offset 2 (sign bit 1): -32767");
        // LHU offset 2 (0x8001): zero extension -> 0x00008001 (+32769)
        do_read(32'h00000012, 3'b101, 32'h00008001, "LHU offset 2 (sign bit 1): 0x8001");

        $display("=================================================================");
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
