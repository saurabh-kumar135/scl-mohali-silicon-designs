`timescale 1ns / 1ps

module tb_gate_bringup;

    reg clk;
    reg rst;
    wire [31:0] debug_pc;
    wire [31:0] debug_x10;

    riscv_top dut (
        .clk(clk),
        .rst(rst),
        .debug_pc(debug_pc),
        .debug_x10(debug_x10)
    );

    always #5 clk = ~clk;

    integer timeout_counter;
    parameter PASS_HALT_PC = 32'h00000278;
    parameter FAIL_HALT_PC = 32'h00000284;

    initial begin
        $display("=================================================================");
        $display("Starting Gate-Level Simulation with SCL 1.2um PDK models (c1d.v)");
        $display("=================================================================");
        clk = 0;
        rst = 1;

        repeat (4) @(posedge clk);
        #1;
        rst = 0;

        timeout_counter = 0;
        while (debug_pc !== PASS_HALT_PC && debug_pc !== FAIL_HALT_PC && timeout_counter < 3000) begin
            @(posedge clk);
            timeout_counter = timeout_counter + 1;
        end

        repeat (5) @(posedge clk);
        #1;

        $display("Simulation finished after %0d cycles.", timeout_counter);
        $display("Final PC: 0x%08h, debug_x10: 0x%08h", debug_pc, debug_x10);

        if (debug_pc === PASS_HALT_PC && debug_x10 === 32'h600D600D) begin
            $display("[PASS] Gate-Level Bring-up ROM: Halted at PC=0x%08h with x10=0x%08h", debug_pc, debug_x10);
        end else begin
            $display("[FAIL] Gate-Level Bring-up ROM: Expected PC=0x%08h, x10=0x600D600D; Got PC=0x%08h, x10=0x%08h",
                     PASS_HALT_PC, debug_pc, debug_x10);
        end
        $finish;
    end

endmodule
