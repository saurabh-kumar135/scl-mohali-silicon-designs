`timescale 1ns/1ps
module tb_alu4_mac_ext;
    reg clk = 0, rst = 1, en = 0, op0 = 0, op1 = 0, din = 0;
    wire res0, res1, res2, res3, flag_c, flag_z;
    wire [3:0] res = {res3, res2, res1, res0};

    alu4_mac dut (
        .clk(clk), .rst(rst), .en(en), .op0(op0), .op1(op1), .din(din),
        .res0(res0), .res1(res1), .res2(res2), .res3(res3),
        .flag_c(flag_c), .flag_z(flag_z)
    );

    always #500 clk = ~clk;

    integer a, b, i;
    integer add_pass = 0, sub_pass = 0, dir_pass = 0, errs = 0;
    integer mac_res_ok = 0, mac_heur_c_ok = 0, mac_true_c_mm = 0;

    task load_ab(input [3:0] av, input [3:0] bv);
        reg [7:0] ab;
        begin
            ab = {av, bv};
            {op1, op0} = 2'b00;
            en = 1;
            for (i = 7; i >= 0; i = i - 1) begin
                din = ab[i];
                @(posedge clk); #1;
            end
        end
    endtask

    task pulse_rst;
        begin
            rst = 1; en = 0; {op1, op0} = 2'b00; din = 0;
            repeat (2) @(posedge clk); #1;
            rst = 0;
        end
    endtask

    integer exp_add, exp_sub;
    integer exp_mac_full, exp_mac_heur_c, acc_prev;
    integer prod_lo;

    initial begin
        // 1. All 16x16 ADD & SUB (with borrow checks a<b, a==b, a>b)
        for (a = 0; a < 16; a = a + 1) begin
            for (b = 0; b < 16; b = b + 1) begin
                pulse_rst();
                load_ab(a[3:0], b[3:0]);

                // ADD
                {op1, op0} = 2'b01; din = 0; @(posedge clk); #1;
                exp_add = a + b;
                if (res !== exp_add[3:0] || flag_c !== exp_add[4] || flag_z !== (exp_add[3:0] == 4'd0)) begin
                    $display("FAIL ADD_%0d_%0d got=%h_%b_%b exp=%h_%b_%b", a, b, res, flag_c, flag_z, exp_add[3:0], exp_add[4], (exp_add[3:0]==0));
                    errs = errs + 1;
                end else begin
                    add_pass = add_pass + 1;
                end

                // SUB (a < b sets borrow flag_c=1, a >= b sets flag_c=0)
                {op1, op0} = 2'b01; din = 1; @(posedge clk); #1;
                exp_sub = (a - b) & 31;
                if (res !== exp_sub[3:0] || flag_c !== exp_sub[4] || flag_z !== (exp_sub[3:0] == 4'd0)) begin
                    $display("FAIL SUB_%0d_%0d got=%h_%b_%b exp=%h_%b_%b", a, b, res, flag_c, flag_z, exp_sub[3:0], exp_sub[4], (exp_sub[3:0]==0));
                    errs = errs + 1;
                end else begin
                    sub_pass = sub_pass + 1;
                end
            end
        end
        $display("PASS ADD_ALL256 count=%0d", add_pass);
        $display("PASS SUB_ALL256 count=%0d", sub_pass);

        // 2. All 16x16 MAC over two MAC steps (step 1: acc=0, din=0; step 2: acc=res1, din=1)
        for (a = 0; a < 16; a = a + 1) begin
            for (b = 0; b < 16; b = b + 1) begin
                pulse_rst();
                load_ab(a[3:0], b[3:0]);

                // Step 1
                acc_prev = 0;
                {op1, op0} = 2'b10; din = 0; @(posedge clk); #1;
                prod_lo = (a * b) & 15;
                exp_mac_full = acc_prev + (a * b) + 0;
                exp_mac_heur_c = ((acc_prev + prod_lo) >= 16) || ((a[3:2] & b[3:2]) != 0);
                if (res !== exp_mac_full[3:0]) begin
                    $display("FAIL MAC1_RES_%0d_%0d got=%h exp=%h", a, b, res, exp_mac_full[3:0]);
                    errs = errs + 1;
                end else begin
                    mac_res_ok = mac_res_ok + 1;
                end
                if (flag_c === exp_mac_heur_c[0]) mac_heur_c_ok = mac_heur_c_ok + 1;
                else begin
                    $display("FAIL MAC1_HEUR_%0d_%0d got_c=%b exp_heur=%b", a, b, flag_c, exp_mac_heur_c[0]);
                    errs = errs + 1;
                end
                if (flag_c !== (exp_mac_full >= 16)) begin
                    mac_true_c_mm = mac_true_c_mm + 1;
                    $display("MAC_FLAGC_MISMATCH step=1 a=%0d b=%0d acc_in=%0d din=0 res=%h got_c=%b true_ovf_c=%b", a, b, acc_prev, res, flag_c, (exp_mac_full >= 16));
                end

                // Step 2
                acc_prev = res;
                {op1, op0} = 2'b10; din = 1; @(posedge clk); #1;
                exp_mac_full = acc_prev + (a * b) + 1;
                exp_mac_heur_c = ((acc_prev + prod_lo + 1) >= 16) || ((a[3:2] & b[3:2]) != 0);
                if (res !== exp_mac_full[3:0]) begin
                    $display("FAIL MAC2_RES_%0d_%0d got=%h exp=%h", a, b, res, exp_mac_full[3:0]);
                    errs = errs + 1;
                end else begin
                    mac_res_ok = mac_res_ok + 1;
                end
                if (flag_c === exp_mac_heur_c[0]) mac_heur_c_ok = mac_heur_c_ok + 1;
                else begin
                    $display("FAIL MAC2_HEUR_%0d_%0d got_c=%b exp_heur=%b", a, b, flag_c, exp_mac_heur_c[0]);
                    errs = errs + 1;
                end
                if (flag_c !== (exp_mac_full >= 16)) begin
                    mac_true_c_mm = mac_true_c_mm + 1;
                    $display("MAC_FLAGC_MISMATCH step=2 a=%0d b=%0d acc_in=%0d din=1 res=%h got_c=%b true_ovf_c=%b", a, b, acc_prev, res, flag_c, (exp_mac_full >= 16));
                end
            end
        end

        // 3. Directed checks: rst mid-operation, en=0 hold, op change while en=1
        // 3a. Load halfway (4 bits), execute ADD -> assert rst=1 mid-op -> verify zeroed
        pulse_rst();
        load_ab(4'd9, 4'd6);
        {op1, op0} = 2'b01; din = 0; @(posedge clk); #1; // acc = 15 (0xF)
        // Start loading partial bits then hit rst=1 mid-load
        {op1, op0} = 2'b00; en = 1; din = 1; @(posedge clk); #1;
        rst = 1; @(posedge clk); #1;
        if (res === 4'h0 && flag_c === 1'b0 && flag_z === 1'b1) begin
            $display("PASS DIR_RST_MID_OP val=%h_%b_%b", res, flag_c, flag_z);
            dir_pass = dir_pass + 1;
        end else begin
            $display("FAIL DIR_RST_MID_OP got=%h_%b_%b exp=0_0_1", res, flag_c, flag_z);
            errs = errs + 1;
        end

        // 3b. en=0 hold across different op/din transitions
        rst = 0;
        load_ab(4'd5, 4'd7);
        {op1, op0} = 2'b01; din = 0; @(posedge clk); #1; // res=0xC, c=0, z=0
        en = 0;
        {op1, op0} = 2'b01; din = 1; @(posedge clk); #1;
        {op1, op0} = 2'b10; din = 1; @(posedge clk); #1;
        {op1, op0} = 2'b11; din = 0; @(posedge clk); #1;
        if (res === 4'hC && flag_c === 1'b0 && flag_z === 1'b0) begin
            $display("PASS DIR_EN0_HOLD val=%h_%b_%b", res, flag_c, flag_z);
            dir_pass = dir_pass + 1;
        end else begin
            $display("FAIL DIR_EN0_HOLD got=%h_%b_%b exp=c_0_0", res, flag_c, flag_z);
            errs = errs + 1;
        end

        // 3c. op changes back-to-back while en=1: ARITH(ADD)->LOGIC(XOR)->ARITH(SUB)->MAC
        en = 1;
        {op1, op0} = 2'b01; din = 0; @(posedge clk); #1; // 5+7=12 (0xC)
        {op1, op0} = 2'b11; din = 0; @(posedge clk); #1; // 5^7=2, c=^(5&7=5)=0
        {op1, op0} = 2'b01; din = 1; @(posedge clk); #1; // 5-7=-2 (0xE), c=1
        {op1, op0} = 2'b10; din = 1; @(posedge clk); #1; // 14 + (35&15=3) + 1 = 18 -> 2, c=1
        if (res === 4'h2 && flag_c === 1'b1 && flag_z === 1'b0) begin
            $display("PASS DIR_OP_CHANGE_EN1 val=%h_%b_%b", res, flag_c, flag_z);
            dir_pass = dir_pass + 1;
        end else begin
            $display("FAIL DIR_OP_CHANGE_EN1 got=%h_%b_%b exp=2_1_0", res, flag_c, flag_z);
            errs = errs + 1;
        end

        $display("SUMMARY add_pass=%0d/256 sub_pass=%0d/256 mac_res_ok=%0d/512 mac_heur_c_ok=%0d/512 mac_true_ovf_flagc_mismatches=%0d/512 dir_pass=%0d/3 errs=%0d",
                 add_pass, sub_pass, mac_res_ok, mac_heur_c_ok, mac_true_c_mm, dir_pass, errs);
        $finish;
    end
endmodule

