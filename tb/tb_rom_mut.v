// =============================================================================
// Testbench: tb_rom_mut
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 003 Mutation Testing Framework)
// Description: Standalone verification wrapper for the 256-word hardware
//              bring-up ROM. Instantiates the real riscv_top (with parameterized
//              combinational ROM), executes up to 2500 cycles (comfortably >2x
//              the ~600-cycle PASS latency), and outputs strictly ONE result line:
//              RESULT <PASS|WRONG_X10|FAIL|TIMEOUT> pc=0x%08h x10=0x%08h
// PASS condition: pc == PASS_HALT_PC && x10 == 0x600D600D
// WRONG_X10 condition: pc == PASS_HALT_PC && x10 != 0x600D600D
// FAIL condition: pc == FAIL_HALT_PC
// TIMEOUT: Neither condition met within cycle bound.
// =============================================================================

`timescale 1ns / 1ps

module tb_rom_mut;
    `include "tb/rom_params.vh"

    reg clk;
    reg rst;
    wire [31:0] debug_pc;
    wire [31:0] debug_x10;

    localparam TIMEOUT_CYCLES = 2500;

    // Instantiate real top-level chip design
    riscv_top #(
        .IMEM_DEPTH(256),
        .DMEM_DEPTH(16)
    ) dut (
        .clk(clk),
        .rst(rst),
        .debug_pc(debug_pc),
        .debug_x10(debug_x10)
    );

    // 100 MHz clock generation
    always #5 clk = ~clk;

    integer cycle_count;
    reg finished;

    initial begin
        clk = 0;
        rst = 1;
        cycle_count = 0;
        finished = 0;

        #20;
        @(negedge clk);
        rst = 0;

        while (cycle_count < TIMEOUT_CYCLES && !finished) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;

            if (debug_pc === PASS_HALT_PC) begin
                if (debug_x10 === 32'h600D600D) begin
                    $display("RESULT PASS pc=0x%08h x10=0x%08h", debug_pc, debug_x10);
                    $display("CONTROL_CYCLE_COUNT %0d", cycle_count);
                end else begin
                    $display("RESULT WRONG_X10 pc=0x%08h x10=0x%08h", debug_pc, debug_x10);
                end
                finished = 1;
            end else if (debug_pc === FAIL_HALT_PC) begin
                $display("RESULT FAIL pc=0x%08h x10=0x%08h", debug_pc, debug_x10);
                finished = 1;
            end
        end

        if (!finished) begin
            $display("RESULT TIMEOUT pc=0x%08h x10=0x%08h", debug_pc, debug_x10);
        end

        $finish;
    end

endmodule
