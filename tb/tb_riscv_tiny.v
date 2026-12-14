`timescale 1ns/1ps
module tb_riscv_tiny;
    reg        clk;
    reg        rst;
    reg        run_en;
    reg        step_pulse;
    reg        ext_bus_en;
    reg        rom_prog_sel;
    reg        irq;
    reg  [2:0] dbg_sel;
    reg  [3:0] gpio_in;
    reg  [7:0] bus_rdata;

    wire [7:0] bus_addr;
    wire [7:0] bus_wdata;
    wire       bus_we;
    wire       bus_rd;
    wire       halted;
    wire       trap;
    wire       pc_lsb;
    wire       heartbeat;

    riscv_tiny dut (
        .clk(clk), .rst(rst), .run_en(run_en), .step_pulse(step_pulse),
        .ext_bus_en(ext_bus_en), .rom_prog_sel(rom_prog_sel), .irq(irq),
        .dbg_sel(dbg_sel), .gpio_in(gpio_in), .bus_rdata(bus_rdata),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_we(bus_we),
        .bus_rd(bus_rd), .halted(halted), .trap(trap),
        .pc_lsb(pc_lsb), .heartbeat(heartbeat)
    );

    reg [7:0] ext_ram [0:255];

    always #50 clk = ~clk;

    // External byte-wide synchronous/registered memory response
    always @(posedge clk) begin
        if (bus_we)
            ext_ram[bus_addr] <= bus_wdata;
    end
    always @(*) begin
        bus_rdata = ext_ram[bus_addr];
    end

    integer errs;
    integer cyc;

    task put_word(input [7:0] addr, input [31:0] w);
        begin
            ext_ram[addr + 0] = w[7:0];
            ext_ram[addr + 1] = w[15:8];
            ext_ram[addr + 2] = w[23:16];
            ext_ram[addr + 3] = w[31:24];
        end
    endtask

    task check_eq(input [255:0] label, input [31:0] got, input [31:0] exp);
        begin
            if (got !== exp) begin
                $display("FAIL %0s: got=%0h exp=%0h", label, got, exp);
                errs = errs + 1;
            end else begin
                $display("PASS %0s: val=%0h", label, got);
            end
        end
    endtask

    initial begin
        errs = 0;
        clk = 0; rst = 1; run_en = 1; step_pulse = 0;
        ext_bus_en = 0; rom_prog_sel = 0; irq = 0;
        dbg_sel = 3'd0; gpio_in = 4'h9;
        for (cyc = 0; cyc < 256; cyc = cyc + 1)
            ext_ram[cyc] = 8'h00;

        $display("=== TESTBENCH: riscv_tiny RV32E SoC ===");

        // -----------------------------------------------------------
        // TEST 1: Boot ROM Prog 0 (Fibonacci loop + ALU + MMIO 0xFC)
        // -----------------------------------------------------------
        repeat (4) @(posedge clk); #1;
        rst = 0;
        for (cyc = 0; cyc < 3000 && !halted; cyc = cyc + 1) begin
            @(posedge clk); #1;
        end
        check_eq("PROG0_HALTED", {31'b0, halted}, 32'd1);
        check_eq("PROG0_NO_TRAP", {31'b0, trap}, 32'd0);
        dbg_sel = 3'd1; #1; check_eq("PROG0_GPIO_OUT", {24'b0, bus_wdata}, 32'hA5);
        dbg_sel = 3'd4; #1; check_eq("PROG0_X1_F5", {24'b0, bus_wdata}, 32'd5);
        dbg_sel = 3'd5; #1; check_eq("PROG0_X2_F6", {24'b0, bus_wdata}, 32'd8);
        dbg_sel = 3'd6; #1; check_eq("PROG0_X3_ZERO", {24'b0, bus_wdata}, 32'd0);
        check_eq("PROG0_EXTRAM_FC", {24'b0, ext_ram[8'hFC]}, 32'hA5);

        // -----------------------------------------------------------
        // TEST 2: Boot ROM Prog 1 (MMIO read + SRAI + JAL + SW/LW RAM)
        // -----------------------------------------------------------
        rst = 1; rom_prog_sel = 1; dbg_sel = 3'd0; gpio_in = 4'h9;
        repeat (4) @(posedge clk); #1;
        rst = 0;
        for (cyc = 0; cyc < 3000 && !halted; cyc = cyc + 1) begin
            @(posedge clk); #1;
        end
        check_eq("PROG1_HALTED", {31'b0, halted}, 32'd1);
        check_eq("PROG1_NO_TRAP", {31'b0, trap}, 32'd0);
        dbg_sel = 3'd1; #1; check_eq("PROG1_GPIO_OUT", {24'b0, bus_wdata}, 32'hE9);
        dbg_sel = 3'd4; #1; check_eq("PROG1_JAL_LINK", {24'b0, bus_wdata}, 32'h18);
        check_eq("PROG1_EXTRAM_80", {24'b0, ext_ram[8'h80]}, 32'hE9);

        // -----------------------------------------------------------
        // TEST 3: External Fetch Program (LUI, SLTI, SLLI, SB/LBU, JALR, EBREAK) using x1..x5
        // -----------------------------------------------------------
        // 0x00: lui  x1, 1         -> x1 = 0x00001000
        // 0x04: addi x1, x0, -5    -> x1 = 0xFFFFFFFB (-5)
        // 0x08: slti x2, x1, 0     -> x2 = 1 (-5 < 0)
        // 0x0C: slli x2, x2, 4     -> x2 = 0x10 (16)
        // 0x10: addi x3, x0, 0x90  -> ext RAM byte addr
        // 0x14: sb   x2, 0(x3)     -> mem[0x90] = 0x10
        // 0x18: lbu  x4, 0(x3)     -> x4 = 0x10
        // 0x1C: addi x4, x4, 0x4C  -> x4 = 0x5C
        // 0x20: addi x3, x0, 0x2C  -> jalr target
        // 0x24: jalr x1, x3, 0     -> skip 0x28, x1=0x28
        // 0x28: addi x4, x0, 0     -> skipped
        // 0x2C: sw   x4, 0xFC(x0)  -> imm=0xFC -> 0x0E402E23 -> out 0x5C
        // 0x30: ebreak
        // Also prepare 0x40..0x48 for IRQ wakeup test (ECALL trap!)
        put_word(8'h00, 32'h000010b7); // lui  x1, 1
        put_word(8'h04, 32'hffb00093); // addi x1, x0, -5
        put_word(8'h08, 32'h0000a113); // slti x2, x1, 0
        put_word(8'h0C, 32'h00411113); // slli x2, x2, 4
        put_word(8'h10, 32'h09000193); // addi x3, x0, 0x90
        put_word(8'h14, 32'h00218023); // sb   x2, 0(x3)
        put_word(8'h18, 32'h0001c203); // lbu  x4, 0(x3)
        put_word(8'h1C, 32'h04c20213); // addi x4, x4, 0x4c
        put_word(8'h20, 32'h02c00193); // addi x3, x0, 0x2c
        put_word(8'h24, 32'h000180e7); // jalr x1, x3, 0
        put_word(8'h28, 32'h00000213); // addi x4, x0, 0
        put_word(8'h2C, 32'h0e402e23); // sw   x4, 0xFC(x0)
        put_word(8'h30, 32'h00100073); // ebreak
        put_word(8'h40, 32'h00000073); // ecall (at 0x40 for IRQ wakeup)

        rst = 1; ext_bus_en = 1; dbg_sel = 3'd0;
        repeat (4) @(posedge clk); #1;
        rst = 0;
        for (cyc = 0; cyc < 6000 && !halted; cyc = cyc + 1) begin
            @(posedge clk); #1;
        end
        check_eq("EXT_HALTED", {31'b0, halted}, 32'd1);
        check_eq("EXT_NO_TRAP", {31'b0, trap}, 32'd0);
        dbg_sel = 3'd1; #1; check_eq("EXT_GPIO_OUT", {24'b0, bus_wdata}, 32'h5C);
        dbg_sel = 3'd4; #1; check_eq("EXT_JALR_LINK", {24'b0, bus_wdata}, 32'h28);
        check_eq("EXT_RAM_90_SB", {24'b0, ext_ram[8'h90]}, 32'h10);

        // -----------------------------------------------------------
        // TEST 4: IRQ wakeup from halt -> jumps to 0x40 -> ECALL sets trap=1
        // -----------------------------------------------------------
        irq = 1; @(posedge clk); #1; irq = 0;
        for (cyc = 0; cyc < 200 && !halted; cyc = cyc + 1) begin
            @(posedge clk); #1;
        end
        check_eq("IRQ_ECALL_TRAP", {31'b0, trap}, 32'd1);

        // -----------------------------------------------------------
        // TEST 5: run_en=0 freeze + step_pulse single step
        // -----------------------------------------------------------
        rst = 1; ext_bus_en = 0; rom_prog_sel = 0; run_en = 0; dbg_sel = 3'd7;
        repeat (4) @(posedge clk); #1;
        rst = 0;
        repeat (10) @(posedge clk); #1;
        check_eq("FREEZE_STATE_0", {29'b0, bus_wdata[5:3]}, 32'd0); // still in S_FETCH (0)
        step_pulse = 1; @(posedge clk); #1; step_pulse = 0;
        @(posedge clk); #1;
        check_eq("STEP_TO_EXEC", {29'b0, bus_wdata[5:3]}, 32'd1); // stepped into S_EXEC (1)

        if (errs == 0)
            $display("ALL RISCV_TINY TESTS PASSED (0 errors)");
        else
            $display("RISCV_TINY TESTS FAILED (%0d errors)", errs);
        $finish;
    end
endmodule
