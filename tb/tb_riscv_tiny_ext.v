`timescale 1ns/1ps
module tb_riscv_tiny_ext;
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

    always #500 clk = ~clk;

    always @(posedge clk) begin
        if (bus_we)
            ext_ram[bus_addr] <= bus_wdata;
    end
    always @(*) begin
        bus_rdata = ext_ram[bus_addr];
    end

    integer i, cyc;
    integer supp_pass, supp_fail, dev_fail;

    task put_word(input [7:0] addr, input [31:0] w);
        begin
            ext_ram[addr + 0] = w[7:0];
            ext_ram[addr + 1] = w[15:8];
            ext_ram[addr + 2] = w[23:16];
            ext_ram[addr + 3] = w[31:24];
        end
    endtask

    task check_word(input [255:0] label, input [7:0] addr, input [31:0] rv32_exp, input integer is_dev);
        reg [31:0] got;
        begin
            got = {ext_ram[addr+3], ext_ram[addr+2], ext_ram[addr+1], ext_ram[addr+0]};
            if (got === rv32_exp) begin
                $display("PASS %0s val=%08h", label, got);
                if (!is_dev) supp_pass = supp_pass + 1;
            end else begin
                $display("FAIL %0s got=%08h exp=%08h", label, got, rv32_exp);
                if (is_dev) dev_fail = dev_fail + 1;
                else supp_fail = supp_fail + 1;
            end
        end
    endtask

    task run_ext_prog(input [255:0] pname);
        begin
            rst = 1; ext_bus_en = 1; rom_prog_sel = 0; dbg_sel = 3'd0; run_en = 1; step_pulse = 0; irq = 0;
            repeat (4) @(posedge clk); #1;
            rst = 0;
            for (cyc = 0; cyc < 12000 && !halted; cyc = cyc + 1) begin
                @(posedge clk); #1;
            end
            if (!halted || trap) begin
                $display("FAIL %0s_HALT_OR_TRAP got=%0d_%0d exp=1_0", pname, halted, trap);
                supp_fail = supp_fail + 1;
            end else begin
                $display("PASS %0s_HALT val=1", pname);
                supp_pass = supp_pass + 1;
            end
        end
    endtask

    `include "tb/ext_riscv_vectors.vh"

    initial begin
        clk = 0; rst = 1; run_en = 1; step_pulse = 0;
        ext_bus_en = 1; rom_prog_sel = 0; irq = 0; dbg_sel = 3'd0; gpio_in = 4'h0;
        supp_pass = 0; supp_fail = 0; dev_fail = 0;

        load_P1A_CMP();
        run_ext_prog("P1A_CMP");
        check_P1A_CMP();

        load_P1B_RTYPE();
        run_ext_prog("P1B_RTYPE");
        check_P1B_RTYPE();

        load_P2A_SHIFTS_REG();
        run_ext_prog("P2A_SHIFTS_REG");
        check_P2A_SHIFTS_REG();

        load_P2B_SHIFTS_IMM();
        run_ext_prog("P2B_SHIFTS_IMM");
        check_P2B_SHIFTS_IMM();

        load_P3_BRANCHES();
        run_ext_prog("P3_BRANCHES");
        check_P3_BRANCHES();

        load_P4_CTRL_X0();
        run_ext_prog("P4_CTRL_X0");
        check_P4_CTRL_X0();

        load_P5_MEM();
        run_ext_prog("P5_MEM");
        check_P5_MEM();

        $display("SUMMARY supported_pass=%0d supported_fail=%0d known_dev_fail=%0d", supp_pass, supp_fail, dev_fail);
        $finish;
    end
endmodule
