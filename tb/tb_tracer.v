`timescale 1ns/1ps

module tb_tracer;

    reg        clk;
    reg        rst;
    reg        en;
    wire [5:0] q;

    // Instantiate unit under test
    tracer_top uut (
        .clk(clk),
        .rst(rst),
        .en (en),
        .q  (q)
    );

    // Clock generator: 1 MHz clock (period = 1000 ns, 500 ns half-period)
    initial clk = 0;
    always #500 clk = ~clk;

    integer i;
    integer errors;
    reg [7:0] expected_count;

    initial begin
        $dumpfile("sim/tracer/tb_tracer.vcd");
        $dumpvars(0, tb_tracer);

        errors = 0;
        expected_count = 8'd0;
        rst = 1;
        en = 0;

        // Apply reset for 3 clock cycles
        repeat (3) @(posedge clk);
        #10; // sample shortly after clock edge

        if (q !== 6'b000000) begin
            $display("[ERROR] Time=%0t: Reset failed! Expected q=0, got q=%b", $time, q);
            errors = errors + 1;
        end else begin
            $display("[INFO] Time=%0t: Reset assertion verified: q = %b", $time, q);
        end

        // Deassert reset, keep disabled (en=0) for 5 cycles
        @(negedge clk);
        rst = 0;
        en = 0;
        repeat (5) @(posedge clk);
        #10;
        if (q !== 6'b000000) begin
            $display("[ERROR] Time=%0t: Disabled hold failed! Expected q=0, got q=%b", $time, q);
            errors = errors + 1;
        end else begin
            $display("[INFO] Time=%0t: Disable hold verified: q remains %b", $time, q);
        end

        // Enable counter and verify through 256 cycles (full 8-bit range)
        @(negedge clk);
        en = 1;

        for (i = 0; i < 256; i = i + 1) begin
            @(posedge clk);
            expected_count = expected_count + 8'd1;
            #10; // sample after propagation delay
            if (q !== expected_count[7:2]) begin
                $display("[ERROR] Time=%0t: Count mismatch at step %0d! Expected q=%b (%0d), got q=%b",
                         $time, i, expected_count[7:2], expected_count[7:2], q);
                errors = errors + 1;
            end
        end

        $display("[INFO] Time=%0t: Completed 256 counting cycles. Current count=%0d, q=%b",
                 $time, expected_count, q);

        // Additional 37 cycles with en=1 before freeze test (expected_count becomes 37, q becomes 6'b001001)
        for (i = 0; i < 37; i = i + 1) begin
            @(posedge clk);
            expected_count = expected_count + 8'd1;
            #10;
            if (q !== expected_count[7:2]) begin
                $display("[ERROR] Time=%0t: Count mismatch at post-rollover step %0d! Expected q=%b (%0d), got q=%b",
                         $time, i, expected_count[7:2], expected_count[7:2], q);
                errors = errors + 1;
            end
        end

        if (expected_count !== 8'd37 || q !== 6'b001001) begin
            $display("[ERROR] Time=%0t: After 37 cycles expected_count=%0d (q=%b), got count=%0d, q=%b",
                     $time, 8'd37, 6'b001001, expected_count, q);
            errors = errors + 1;
        end else begin
            $display("[INFO] Time=%0t: Verified 37 additional cycles: expected_count=%0d, q=%b",
                     $time, expected_count, q);
        end

        // Test enable freeze: disable en, wait 4 cycles, count must hold
        @(negedge clk);
        en = 0;
        repeat (4) @(posedge clk);
        #10;
        if (q !== expected_count[7:2]) begin
            $display("[ERROR] Time=%0t: Value changed while en=0! Expected q=%b, got q=%b",
                     $time, expected_count[7:2], q);
            errors = errors + 1;
        end else begin
            $display("[INFO] Time=%0t: Counter freeze verified with en=0", $time);
        end

        // Test synchronous reset while en=1
        @(negedge clk);
        rst = 1;
        en = 1;
        @(posedge clk);
        #10;
        if (q !== 6'b000000) begin
            $display("[ERROR] Time=%0t: Synchronous reset failed! Expected q=0, got q=%b", $time, q);
            errors = errors + 1;
        end else begin
            $display("[INFO] Time=%0t: Synchronous reset verified successfully: q=%b", $time, q);
        end

        // Final verdict
        if (errors == 0) begin
            $display("=================================================");
            $display("PASS: All tracer_top simulation checks succeeded!");
            $display("=================================================");
            $finish(0);
        end else begin
            $display("=================================================");
            $display("FAIL: %0d error(s) detected during simulation!", errors);
            $display("=================================================");
            $finish(1);
        end
    end

endmodule

