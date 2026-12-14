// =============================================================================
// Testbench: tb_regfile
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Directed self-checking testbench for RV32E Register File.
//              - Verifies x0 is hardwired to zero (ignores writes, reads 0).
//              - Verifies read/write across all architectural registers x1-x15.
//              - Verifies simultaneous independent dual-port reads.
//              - Verifies invalid RV32E registers (x16-x31) return 0 and drop writes.
//              - Verifies synchronous active-high reset behavior.
// =============================================================================

`timescale 1ns / 1ps

module tb_regfile;

    reg         clk;
    reg         rst;
    reg         we;
    reg  [4:0]  raddr1;
    reg  [4:0]  raddr2;
    reg  [4:0]  waddr;
    reg  [31:0] wdata;
    wire [31:0] rdata1;
    wire [31:0] rdata2;
    wire [31:0] debug_x10;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i;

    register_file dut (
        .clk      (clk),
        .rst      (rst),
        .we       (we),
        .raddr1   (raddr1),
        .raddr2   (raddr2),
        .waddr    (waddr),
        .wdata    (wdata),
        .rdata1   (rdata1),
        .rdata2   (rdata2),
        .debug_x10(debug_x10)
    );

    // Clock generation: 10 ns period (100 MHz)
    always #5 clk = ~clk;

    task check_ports;
        input [31:0] exp1;
        input [31:0] exp2;
        input [383:0] test_name;
        begin
            #1;
            if (rdata1 === exp1 && rdata2 === exp2) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: rdata1=0x%08h, rdata2=0x%08h", test_name, rdata1, rdata2);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: expected (0x%08h, 0x%08h), got (0x%08h, 0x%08h)",
                         test_name, exp1, exp2, rdata1, rdata2);
            end
        end
    endtask

    initial begin
        clk = 0;
        rst = 1;
        we = 0;
        raddr1 = 0;
        raddr2 = 0;
        waddr = 0;
        wdata = 0;

        $display("=================================================================");
        $display("Starting Directed Register File Verification (tb_regfile)");
        $display("=================================================================");

        // 1. Reset check
        @(posedge clk);
        #1;
        rst = 0;
        @(posedge clk);

        // Confirm all x0-x15 read 0 after reset
        for (i = 0; i <= 15; i = i + 1) begin
            raddr1 = i;
            raddr2 = i;
            check_ports(32'd0, 32'd0, "Initial Zero Read");
        end

        // 2. Write to x0 should be strictly ignored
        @(posedge clk);
        we = 1;
        waddr = 5'd0;
        wdata = 32'hDEADBEEF;
        @(posedge clk);
        we = 0;
        raddr1 = 5'd0;
        raddr2 = 5'd0;
        check_ports(32'd0, 32'd0, "x0 Hardwired to Zero");

        // 3. Write and read each register x1 through x15 with distinct patterns
        for (i = 1; i <= 15; i = i + 1) begin
            @(posedge clk);
            we = 1;
            waddr = i;
            wdata = 32'h10000000 + i;
            @(posedge clk);
            we = 0;
            raddr1 = i;
            raddr2 = 5'd0;
            check_ports(32'h10000000 + i, 32'd0, "Write-Read x1..x15");
        end

        // 4. Simultaneous dual-port read check across registers
        raddr1 = 5'd5;
        raddr2 = 5'd10;
        check_ports(32'h10000005, 32'h1000000A, "Dual Read Ports x5 & x10");

        // 5. Verify direct debug_x10 output matches x10
        #1;
        if (debug_x10 === 32'h1000000A) begin
            pass_count = pass_count + 1;
            $display("[PASS] debug_x10 output matches x10: 0x%08h", debug_x10);
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] debug_x10 mismatch: expected 0x1000000A, got 0x%08h", debug_x10);
        end

        // 6. Test illegal registers > 15 (RV32E non-existent registers x16-x31)
        for (i = 16; i <= 31; i = i + 1) begin
            // Attempt write to x16-x31
            @(posedge clk);
            we = 1;
            waddr = i;
            wdata = 32'hBAADF00D;
            @(posedge clk);
            we = 0;
            raddr1 = i;
            raddr2 = i;
            check_ports(32'd0, 32'd0, "Illegal Register > 15 Reads 0 and Ignores Write");
        end

        // 7. Verify synchronous active-high reset clears x1-x15
        @(posedge clk);
        rst = 1;
        @(posedge clk);
        #1;
        rst = 0;
        raddr1 = 5'd5;
        raddr2 = 5'd10;
        check_ports(32'd0, 32'd0, "Synchronous Reset Clears Registers");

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
