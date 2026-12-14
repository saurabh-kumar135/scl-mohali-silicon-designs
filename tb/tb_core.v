// =============================================================================
// Testbench: tb_core
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 002)
// Description: Multi-suite system verification testbench:
//              - Suites 1-4: Core unit programs (riscv_top_sim)
//              - Suite 5: Real riscv_top with baked-in ROM (rom/bringup.hex)
//              - Suite 6: All branch conditions forward/backward + full regfile check
//              - Suite 7: Memory sub-words & offsets + full regfile & dmem check
//              - Suite 8: x0 immutability & link discard + full regfile check
// Style: Self-checking, widened 48-char test names, final summary line.
// =============================================================================

`timescale 1ns / 1ps

module tb_core;
    `include "tb/rom_params.vh"

    reg         clk;
    reg         rst;

    // Signals for simulation top (Suites 1-4, 6-8)
    wire [31:0] sim_debug_pc;
    wire [31:0] sim_debug_x10;

    // Signals for real hardware top with baked-in ROM (Suite 5)
    wire [31:0] rom_debug_pc;
    wire [31:0] rom_debug_x10;

    integer pass_count = 0;
    integer fail_count = 0;
    integer timeout_counter;

    // Instantiate Simulation Top-Level (RAM imem model with $readmemh)
    riscv_top_sim #(
        .IMEM_DEPTH(64),
        .DMEM_DEPTH(64)
    ) dut_sim (
        .clk      (clk),
        .rst      (rst),
        .debug_pc (sim_debug_pc),
        .debug_x10(sim_debug_x10)
    );

    // Instantiate Real Hardware Top-Level (Baked-in ROM)
    riscv_top #(
        .IMEM_DEPTH(256),
        .DMEM_DEPTH(64)
    ) dut_rom (
        .clk      (clk),
        .rst      (rst),
        .debug_pc (rom_debug_pc),
        .debug_x10(rom_debug_x10)
    );

    // 100 MHz clock generation
    always #5 clk = ~clk;

    // Task to run program on simulation top
    task run_sim_program;
        input [255:0] prog_file;
        input [31:0]  expected_halt_pc;
        input [31:0]  expected_x10;
        input [383:0] suite_name;
        integer i;
        begin
            $display("-----------------------------------------------------------------");
            $display("Loading Program: %0s for [%0s]", prog_file, suite_name);

            // Assert synchronous reset and clear memories
            rst = 1;
            for (i = 0; i < 64; i = i + 1) begin
                dut_sim.imem.mem[i] = 32'h00000013; // Fill with NOPs
                dut_sim.dmem.mem[i] = 32'h00000000;
            end

            // Load hex program into instruction memory
            $readmemh(prog_file, dut_sim.imem.mem);

            // Hold reset for 4 clock cycles
            repeat (4) @(posedge clk);
            #1;
            rst = 0;

            // Run until core reaches halt loop or timeout
            timeout_counter = 0;
            while (sim_debug_pc !== expected_halt_pc && timeout_counter < 1000) begin
                @(posedge clk);
                timeout_counter = timeout_counter + 1;
            end

            // Allow extra cycles in halt loop for stabilization
            repeat (5) @(posedge clk);
            #1;

            if (sim_debug_pc === expected_halt_pc && sim_debug_x10 === expected_x10) begin
                pass_count = pass_count + 1;
                $display("[PASS] %0s: Halted at PC=0x%08h, debug_x10=0x%08h (%0d) in %0d cycles",
                         suite_name, sim_debug_pc, sim_debug_x10, $signed(sim_debug_x10), timeout_counter);
            end else begin
                fail_count = fail_count + 1;
                $display("[FAIL] %0s: Expected PC=0x%08h, x10=0x%08h; Got PC=0x%08h, x10=0x%08h (timeout=%0d)",
                         suite_name, expected_halt_pc, expected_x10, sim_debug_pc, sim_debug_x10, timeout_counter);
            end
        end
    endtask

    initial begin
        clk = 0;
        rst = 1;

        $display("=================================================================");
        $display("Starting RV32E System-Level Core Verification (tb_core)");
        $display("=================================================================");

        // -------------------------------------------------------------
        // Suite 1: Arithmetic & Logic & Shifts
        // -------------------------------------------------------------
        run_sim_program("tb/prog_basic.hex", 32'h00000030, 32'd42, "Suite 1: Arithmetic & Shifts");

        // -------------------------------------------------------------
        // Suite 2: Data Memory Load / Store
        // -------------------------------------------------------------
        run_sim_program("tb/prog_mem.hex", 32'h00000010, 32'hCAFEBABE, "Suite 2: Memory Load/Store");

        // -------------------------------------------------------------
        // Suite 3: Control Flow (Loop, Branch, JAL, JALR)
        // -------------------------------------------------------------
        run_sim_program("tb/prog_control.hex", 32'h00000028, 32'd55, "Suite 3: Control Flow");

        // -------------------------------------------------------------
        // Suite 4: Discriminative RV32E Illegal Register Constraint (x16+ Treated as NOP)
        // -------------------------------------------------------------
        run_sim_program("tb/prog_illegal.hex", 32'h00000010, 32'd119, "Suite 4: RV32E Illegal Regs NOP");

        // -------------------------------------------------------------
        // Suite 5: Real riscv_top with Baked-in ROM (rom/bringup.hex)
        // -------------------------------------------------------------
        $display("-----------------------------------------------------------------");
        $display("Running Hardware Bring-up ROM on real riscv_top (Suite 5)");
        rst = 1;
        repeat (4) @(posedge clk);
        #1;
        rst = 0;

        timeout_counter = 0;
        while (rom_debug_pc !== PASS_HALT_PC && rom_debug_pc !== FAIL_HALT_PC && timeout_counter < 2500) begin
            @(posedge clk);
            timeout_counter = timeout_counter + 1;
        end
        repeat (5) @(posedge clk);
        #1;

        if (rom_debug_pc === PASS_HALT_PC && rom_debug_x10 === 32'h600D600D) begin
            pass_count = pass_count + 1;
            $display("[PASS] Suite 5: Baked-in ROM Bring-up: Halted at PC=0x%08h, debug_x10=0x%08h in %0d cycles",
                     rom_debug_pc, rom_debug_x10, timeout_counter);
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] Suite 5: Baked-in ROM Bring-up: Expected PC=0x%08h, x10=0x600D600D; Got PC=0x%08h, x10=0x%08h in %0d cycles",
                     PASS_HALT_PC, rom_debug_pc, rom_debug_x10, timeout_counter);
        end

        // -------------------------------------------------------------
        // Suite 6: In-Core All Branches (BEQ, BNE, BLT, BGE, BLTU, BGEU Fwd/Back)
        // -------------------------------------------------------------
        run_sim_program("tb/prog_branch_all.hex", 32'h00000074, 32'd60, "Suite 6: In-Core All Branches");
        // Verify all registers x1..x15
        if (dut_sim.core.reg_file.r1  === 32'hFFFFFFF6 &&
            dut_sim.core.reg_file.r2  === 32'd10 &&
            dut_sim.core.reg_file.r3  === 32'd10 &&
            dut_sim.core.reg_file.r4  === 32'hFFFFFFF6 &&
            dut_sim.core.reg_file.r5  === 32'd0 &&
            dut_sim.core.reg_file.r6  === 32'd15 &&
            dut_sim.core.reg_file.r7  === 32'd0 &&
            dut_sim.core.reg_file.r8  === 32'd0 &&
            dut_sim.core.reg_file.r9  === 32'd0 &&
            dut_sim.core.reg_file.r10 === 32'd60 &&
            dut_sim.core.reg_file.r11 === 32'd0 &&
            dut_sim.core.reg_file.r12 === 32'd0 &&
            dut_sim.core.reg_file.r13 === 32'd0 &&
            dut_sim.core.reg_file.r14 === 32'd0 &&
            dut_sim.core.reg_file.r15 === 32'd0) begin
            $display("[PASS] Suite 6: Full Register File x1..x15 State Verification");
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] Suite 6: Full Register File State Mismatch");
        end

        // -------------------------------------------------------------
        // Suite 7: Memory Non-Zero / Negative Offsets & Sub-words
        // -------------------------------------------------------------
        run_sim_program("tb/prog_mem_ext.hex", 32'h0000003C, 32'd77, "Suite 7: Memory Offsets & Sub-words");
        if (dut_sim.core.reg_file.r1  === 32'd16 &&
            dut_sim.core.reg_file.r2  === 32'h12345678 &&
            dut_sim.core.reg_file.r3  === 32'h12345678 &&
            dut_sim.core.reg_file.r4  === 32'h2468ACF0 &&
            dut_sim.core.reg_file.r5  === 32'hFFFFFFF0 &&
            dut_sim.core.reg_file.r6  === 32'hFFFFFFF0 &&
            dut_sim.core.reg_file.r7  === 32'h000000F0 &&
            dut_sim.core.reg_file.r8  === 32'hFFFFFF00 &&
            dut_sim.core.reg_file.r9  === 32'hFFFFFF00 &&
            dut_sim.core.reg_file.r10 === 32'd77 &&
            dut_sim.core.reg_file.r11 === 32'h0000FF00 &&
            dut_sim.core.reg_file.r12 === 32'd0 &&
            dut_sim.core.reg_file.r13 === 32'd0 &&
            dut_sim.core.reg_file.r14 === 32'd0 &&
            dut_sim.core.reg_file.r15 === 32'd0 &&
            dut_sim.dmem.mem[0]            === 32'd0 &&
            dut_sim.dmem.mem[1]            === 32'd0 &&
            dut_sim.dmem.mem[2]            === 32'd0 &&
            dut_sim.dmem.mem[3]            === 32'h12345678 &&
            dut_sim.dmem.mem[4]            === 32'hFF00F000 &&
            dut_sim.dmem.mem[5]            === 32'd0 &&
            dut_sim.dmem.mem[6]            === 32'd0 &&
            dut_sim.dmem.mem[7]            === 32'd0 &&
            dut_sim.dmem.mem[8]            === 32'd0 &&
            dut_sim.dmem.mem[9]            === 32'd0 &&
            dut_sim.dmem.mem[10]           === 32'd0 &&
            dut_sim.dmem.mem[11]           === 32'd0 &&
            dut_sim.dmem.mem[12]           === 32'd0 &&
            dut_sim.dmem.mem[13]           === 32'd0 &&
            dut_sim.dmem.mem[14]           === 32'd0 &&
            dut_sim.dmem.mem[15]           === 32'd0) begin
            $display("[PASS] Suite 7: Full Register File and Data Memory Word State Verification");
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] Suite 7: Register File or Data Memory Word State Mismatch");
        end

        // -------------------------------------------------------------
        // Suite 8: x0 Immutability & Link Discard
        // -------------------------------------------------------------
        run_sim_program("tb/prog_x0.hex", 32'h00000028, 32'd30, "Suite 8: x0 Immutability & Link Discard");
        if (dut_sim.core.reg_file.r1  === 32'd10 &&
            dut_sim.core.reg_file.r2  === 32'd36 &&
            dut_sim.core.reg_file.r3  === 32'd0 &&
            dut_sim.core.reg_file.r4  === 32'd0 &&
            dut_sim.core.reg_file.r5  === 32'd0 &&
            dut_sim.core.reg_file.r6  === 32'd0 &&
            dut_sim.core.reg_file.r7  === 32'd0 &&
            dut_sim.core.reg_file.r8  === 32'd0 &&
            dut_sim.core.reg_file.r9  === 32'd0 &&
            dut_sim.core.reg_file.r10 === 32'd30 &&
            dut_sim.core.reg_file.r11 === 32'd0 &&
            dut_sim.core.reg_file.r12 === 32'd0 &&
            dut_sim.core.reg_file.r13 === 32'd0 &&
            dut_sim.core.reg_file.r14 === 32'd0 &&
            dut_sim.core.reg_file.r15 === 32'd0 &&
            dut_sim.dmem.mem[0]            === 32'd10) begin
            $display("[PASS] Suite 8: Full Register File and Data Memory Word State Verification");
        end else begin
            fail_count = fail_count + 1;
            $display("[FAIL] Suite 8: Register File or Data Memory Word State Mismatch");
        end

        $display("=================================================================");
        if (fail_count == 0)
            $display("TEST RESULT: PASS (Total suites: %0d, Passed: %0d, Failed: %0d)",
                     pass_count, pass_count, fail_count);
        else
            $display("TEST RESULT: FAIL (Total suites: %0d, Passed: %0d, Failed: %0d)",
                     pass_count + fail_count, pass_count, fail_count);
        $display("=================================================================");
        $finish;
    end

endmodule
