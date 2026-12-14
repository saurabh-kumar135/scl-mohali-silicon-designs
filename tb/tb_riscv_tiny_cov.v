`timescale 1ns/1ps
module tb_riscv_tiny_cov;
    reg clk = 0, rst = 1, run_en = 1, step_pulse = 0, ext_bus_en = 1, rom_prog_sel = 0, irq = 0;
    reg [2:0] dbg_sel = 0;
    reg [3:0] gpio_in = 4'h5;
    reg [7:0] bus_rdata;
    wire [7:0] bus_addr, bus_wdata;
    wire bus_we, bus_rd, halted, trap, pc_lsb, heartbeat;
    reg [7:0] ext_ram [0:255];

    riscv_tiny dut (
        .clk(clk), .rst(rst), .run_en(run_en), .step_pulse(step_pulse),
        .ext_bus_en(ext_bus_en), .rom_prog_sel(rom_prog_sel), .irq(irq),
        .dbg_sel(dbg_sel), .gpio_in(gpio_in), .bus_rdata(bus_rdata),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata), .bus_we(bus_we), .bus_rd(bus_rd),
        .halted(halted), .trap(trap), .pc_lsb(pc_lsb), .heartbeat(heartbeat)
    );
    always #50 clk = ~clk;
    always @(posedge clk) if (bus_we) ext_ram[bus_addr] <= bus_wdata;
    always @(*) bus_rdata = ext_ram[bus_addr];

    integer cyc, errs = 0;
    task put_w(input [7:0] a, input [31:0] w);
        begin ext_ram[a]=w[7:0]; ext_ram[a+1]=w[15:8]; ext_ram[a+2]=w[23:16]; ext_ram[a+3]=w[31:24]; end
    endtask
    task chk(input [191:0] tag, input [31:0] got, input [31:0] exp);
        if (got !== exp) begin $display("FAIL %0s: got=%0h exp=%0h", tag, got, exp); errs=errs+1; end
        else $display("PASS %0s: val=%0h", tag, got);
    endtask

    initial begin
        for (cyc = 0; cyc < 256; cyc = cyc + 1) ext_ram[cyc] = 0;
        // Comprehensive ISA coverage in ext_ram:
        // 0x00: auipc x1, 0       (0x00000097) -> x1 = 0x00
        // 0x04: addi  x1, x0, 0x15(0x01500093) -> x1 = 0x15
        // 0x08: addi  x2, x0, 0x0E(0x00e00113) -> x2 = 0x0E
        // 0x0C: and   x3, x1, x2  (0x0020f1b3) -> x3 = 0x04
        // 0x10: or    x3, x3, x2  (0x0021e1b3) -> x3 = 0x0E
        // 0x14: xor   x3, x3, x1  (0x0011c1b3) -> x3 = 0x1B
        // 0x18: addi  x4, x0, 2   (0x00200213) -> x4 = 2
        // 0x1C: sll   x3, x3, x4  (0x004191b3) -> x3 = 0x6C
        // 0x20: srl   x3, x3, x4  (0x0041d1b3) -> x3 = 0x1B
        // 0x24: srli  x3, x3, 1   (0x0011d193) -> x3 = 0x0D
        // 0x28: lui   x4, 0x80000 (0x80000237) -> x4 = 0x80000000 (signed neg)
        // 0x2C: slt   x2, x4, x3  (0x00322133) -> x2 = 1 (-2^31 < 13)
        // 0x30: sltu  x2, x3, x4  (0x0041b133) -> x2 = 1 (13 < 0x80000000)
        // 0x34: srai  x4, x4, 31  (0x41f25213) -> x4 = 0xFFFFFFFF (-1)
        // 0x38: sra   x4, x4, x2  (0x40225233) -> x4 = 0xFFFFFFFF (sign kept)
        // 0x3C: beq   x2, x0, +8  (0x00010463) -> NOT taken (1 != 0)
        // 0x40: bge   x3, x4, +8  (0x0041d463) -> TAKEN (13 >= -1) -> skip 0x44 to 0x48
        // 0x44: ecall             (0x00000073) -> fail trap if reached!
        // 0x48: bgeu  x4, x3, +8  (0x00327463) -> TAKEN (0xFFFFFFFF >= 13) -> skip 0x4C to 0x50
        // 0x4C: ecall             (0x00000073) -> fail trap if reached!
        // 0x50: blt   x4, x3, +8  (0x00324463) -> TAKEN (-1 < 13) -> skip 0x54 to 0x58
        // 0x54: ecall             (0x00000073) -> fail trap if reached!
        // 0x58: bltu  x3, x4, +8  (0x0041e463) -> TAKEN (13 < 0xFFFFFFFF) -> skip 0x5C to 0x60
        // 0x5C: ecall             (0x00000073) -> fail trap if reached!
        // 0x60: sh    x3, 0xA0(x0)(0x0a301023) -> 4-byte store per RTL (0x0D,0,0,0)
        // 0x64: lh    x1, 0xA0(x0)(0x0a001083) -> 4-byte load -> x1=0x0D
        // 0x68: sw    x1, 0xFC(x0)(0x0e102e23) -> gpio_out = 0x0D
        // 0x6C: ebreak            (0x00100073)
        put_w(8'h00, 32'h00000097); put_w(8'h04, 32'h01500093); put_w(8'h08, 32'h00e00113);
        put_w(8'h0C, 32'h0020f1b3); put_w(8'h10, 32'h0021e1b3); put_w(8'h14, 32'h0011c1b3);
        put_w(8'h18, 32'h00200213); put_w(8'h1C, 32'h004191b3); put_w(8'h20, 32'h0041d1b3);
        put_w(8'h24, 32'h0011d193); put_w(8'h28, 32'h80000237); put_w(8'h2C, 32'h00322133);
        put_w(8'h30, 32'h0041b133); put_w(8'h34, 32'h41f25213); put_w(8'h38, 32'h40225233);
        put_w(8'h3C, 32'h00010463); put_w(8'h40, 32'h0041d463); put_w(8'h44, 32'h00000073);
        put_w(8'h48, 32'h00327463); put_w(8'h4C, 32'h00000073); put_w(8'h50, 32'h00324463);
        put_w(8'h54, 32'h00000073); put_w(8'h58, 32'h0041e463); put_w(8'h5C, 32'h00000073);
        put_w(8'h60, 32'h0a301023); put_w(8'h64, 32'h0a001083); put_w(8'h68, 32'h0e102e23);
        put_w(8'h6C, 32'h00100073);

        rst = 1; dbg_sel = 3'd0; repeat (4) @(posedge clk); #1; rst = 0;
        for (cyc = 0; cyc < 15000 && !halted; cyc = cyc + 1) begin @(posedge clk); #1; end
        chk("COV_HALTED", {31'b0, halted}, 32'd1);
        chk("COV_NO_TRAP", {31'b0, trap}, 32'd0);
        chk("COV_PC_LSB_6C", {31'b0, pc_lsb}, 32'd1);
        dbg_sel = 3'd1; #1; chk("COV_GPIO_OUT", {24'b0, bus_wdata}, 32'h0D);
        dbg_sel = 3'd2; #1; chk("COV_PC_LO", {24'b0, bus_wdata}, 32'h6C);
        dbg_sel = 3'd4; #1; chk("COV_X1_LH", {24'b0, bus_wdata}, 32'h0D);
        dbg_sel = 3'd5; #1; chk("COV_X2_SLTU", {24'b0, bus_wdata}, 32'd1);
        dbg_sel = 3'd6; #1; chk("COV_X3_SRLI", {24'b0, bus_wdata}, 32'h0D);
        chk("COV_EXTRAM_FC", {24'b0, ext_ram[8'hFC]}, 32'h0D);

        if (errs == 0) $display("ALL RISCV_TINY COVERAGE TESTS PASSED (0 errors)");
        else $fatal(1);
        $finish;
    end
endmodule
