`timescale 1ns/1ps

module tb_alu4_mac;
    reg clk = 0, rst = 1, en = 0, op0 = 0, op1 = 0, din = 0;
    wire res0, res1, res2, res3, flag_c, flag_z;
    wire [3:0] res = {res3, res2, res1, res0};

    alu4_mac dut (
        .clk(clk), .rst(rst), .en(en), .op0(op0), .op1(op1), .din(din),
        .res0(res0), .res1(res1), .res2(res2), .res3(res3),
        .flag_c(flag_c), .flag_z(flag_z)
    );

    always #50 clk = ~clk;
    integer errs = 0;

    task shift_operands;
        input [3:0] a;
        input [3:0] b;
        integer i;
        reg [7:0] ab;
        begin
            ab = {a, b};
            {op1, op0} = 2'b00;
            en = 1;
            for (i = 7; i >= 0; i = i - 1) begin
                din = ab[i];
                @(posedge clk); #1;
            end
        end
    endtask

    task check_res;
        input [127:0] tag;
        input [3:0] exp_r;
        input exp_c;
        input exp_z;
        begin
            if (res !== exp_r || flag_c !== exp_c || flag_z !== exp_z) begin
                $display("FAIL %0s: res=%h(exp %h) c=%b(exp %b) z=%b(exp %b)",
                         tag, res, exp_r, flag_c, exp_c, flag_z, exp_z);
                errs = errs + 1;
            end else begin
                $display("PASS %0s: res=%h c=%b z=%b", tag, res, flag_c, flag_z);
            end
        end
    endtask

    initial begin
        $display("=== RTL TESTBENCH: alu4_mac ===");
        rst = 1; en = 0; repeat (4) @(posedge clk); #1;
        check_res("RESET", 4'h0, 1'b0, 1'b1);

        rst = 0;
        // ADD: 12 + 7 = 19 -> acc=3, carry=1, zero=0
        shift_operands(4'hC, 4'h7);
        {op1, op0} = 2'b01; din = 0; @(posedge clk); #1;
        check_res("ADD_12_7", 4'h3, 1'b1, 1'b0);

        // SUB: 12 - 7 = 5, carry=0, zero=0
        {op1, op0} = 2'b01; din = 1; @(posedge clk); #1;
        check_res("SUB_12_7", 4'h5, 1'b0, 1'b0);

        // SUB ZERO: 3 - 3 = 0, carry=0, zero=1
        shift_operands(4'h3, 4'h3);
        {op1, op0} = 2'b01; din = 1; @(posedge clk); #1;
        check_res("SUB_ZERO", 4'h0, 1'b0, 1'b1);

        // MAC: acc=0 + (3 * 4) + 1 = 13 (0xD), carry=0
        shift_operands(4'h3, 4'h4);
        {op1, op0} = 2'b10; din = 1; @(posedge clk); #1;
        check_res("MAC1", 4'hD, 1'b0, 1'b0);

        // MAC2: acc=13 + (3 * 4) + 0 = 25 -> acc=9, carry=1
        {op1, op0} = 2'b10; din = 0; @(posedge clk); #1;
        check_res("MAC2_OVF", 4'h9, 1'b1, 1'b0);

        // XOR: 0xA ^ 0x3 = 0x9, carry=^(0x2)=1
        shift_operands(4'hA, 4'h3);
        {op1, op0} = 2'b11; din = 0; @(posedge clk); #1;
        check_res("XOR", 4'h9, 1'b1, 1'b0);

        // AND: 0xA & 0x3 = 0x2, carry=1
        {op1, op0} = 2'b11; din = 1; @(posedge clk); #1;
        check_res("AND", 4'h2, 1'b1, 1'b0);

        // AND ZERO: 0xA & 0x5 = 0x0, carry=0, zero=1
        shift_operands(4'hA, 4'h5);
        {op1, op0} = 2'b11; din = 1; @(posedge clk); #1;
        check_res("AND_ZERO", 4'h0, 1'b0, 1'b1);

        // Hold en=0 check
        en = 0; {op1, op0} = 2'b01; din = 0; repeat (4) @(posedge clk); #1;
        check_res("HOLD_EN0", 4'h0, 1'b0, 1'b1);

        if (errs == 0) begin
            $display("ALL ALU4_MAC RTL TESTS PASSED (0 errors)");
        end else begin
            $display("ALU4_MAC RTL FAILED (%0d errors)", errs);
            $fatal(1);
        end
        $finish;
    end
endmodule
