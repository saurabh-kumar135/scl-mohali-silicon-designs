`timescale 1ns/1ps
module tb_alu4_mac_cov;
    reg clk = 0, rst = 1, en = 0, op0 = 0, op1 = 0, din = 0;
    wire [5:0] pnr_out;
    alu4_mac dut (
        .clk(clk), .rst(rst), .en(en), .op0(op0), .op1(op1), .din(din),
        .res0(pnr_out[0]), .res1(pnr_out[1]), .res2(pnr_out[2]), .res3(pnr_out[3]),
        .flag_c(pnr_out[4]), .flag_z(pnr_out[5])
    );
    wire [3:0] res = pnr_out[3:0];
    wire flag_c = pnr_out[4], flag_z = pnr_out[5];
    always #50 clk = ~clk;
    integer errs = 0;

    task load_ab(input [3:0] a, input [3:0] b);
        integer i;
        reg [7:0] ab;
        begin
            ab = {a, b};
            {op1, op0} = 2'b00; en = 1;
            for (i = 7; i >= 0; i = i - 1) begin
                din = ab[i]; @(posedge clk); #1;
            end
        end
    endtask

    task chk(input [191:0] tag, input [3:0] er, input ec, input ez);
        if (res !== er || flag_c !== ec || flag_z !== ez) begin
            $display("FAIL %0s: got res=%h c=%b z=%b exp res=%h c=%b z=%b", tag, res, flag_c, flag_z, er, ec, ez);
            errs = errs + 1;
        end else begin
            $display("PASS %0s: res=%h c=%b z=%b", tag, res, flag_c, flag_z);
        end
    endtask

    initial begin
        rst = 1; en = 0; repeat (3) @(posedge clk); #1;
        chk("COLD_RESET", 4'h0, 1'b0, 1'b1);
        rst = 0;

        // 1. a < b borrow check: 2 - 5 = -3 (0xD), carry_r=1 (borrow)
        load_ab(4'd2, 4'd5);
        {op1, op0} = 2'b01; din = 1; @(posedge clk); #1;
        chk("SUB_BORROW_2_5", 4'hD, 1'b1, 1'b0);

        // 2. MAC heuristic cases flagged in audit (acc starts 0xD):
        // Reset acc to 0 first
        rst = 1; @(posedge clk); #1; rst = 0;
        // 3 * 6 = 18 -> prod_lo[3:0]=2, op_a=0011, op_b=0110 -> heuristic c=0 (acc=2)
        load_ab(4'd3, 4'd6);
        {op1, op0} = 2'b10; din = 0; @(posedge clk); #1;
        chk("MAC_3_6_HEUR", 4'h2, 1'b0, 1'b0);

        // Reset acc to 0: 7 * 3 = 21 -> prod_lo[3:0]=5, op_a=0111, op_b=0011 -> heuristic c=0 (acc=5)
        rst = 1; @(posedge clk); #1; rst = 0;
        load_ab(4'd7, 4'd3);
        {op1, op0} = 2'b10; din = 0; @(posedge clk); #1;
        chk("MAC_7_3_HEUR", 4'h5, 1'b0, 1'b0);

        // 3. ADD overflow to exact 0: 15 + 1 = 16 -> res=0, c=1, z=1
        load_ab(4'hF, 4'h1);
        {op1, op0} = 2'b01; din = 0; @(posedge clk); #1;
        chk("ADD_WRAP_ZERO", 4'h0, 1'b1, 1'b1);

        // 4. XOR parity even vs odd: A^3=9, ^(A&3=2)=1; C^C=0, ^(C&C=C)=0
        load_ab(4'hC, 4'hC);
        {op1, op0} = 2'b11; din = 0; @(posedge clk); #1;
        chk("XOR_SAME_ZERO", 4'h0, 1'b0, 1'b1);

        if (errs == 0) $display("ALL ALU4_MAC COVERAGE TESTS PASSED (0 errors)");
        else $fatal(1);
        $finish;
    end
endmodule
