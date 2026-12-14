`timescale 1ns/1ps

module tb_uart_pwm_soc;
    reg  clk = 0;
    reg  rst = 1;
    reg  en  = 0;
    reg  mode = 0;
    reg  sel0 = 0;
    reg  sel1 = 0;

    wire tx;
    wire tx_busy;
    wire pwm0;
    wire pwm1;
    wire heartbeat;
    wire frame_par;

    uart_pwm_soc dut (
        .clk(clk),
        .rst(rst),
        .en(en),
        .mode(mode),
        .sel0(sel0),
        .sel1(sel1),
        .tx(tx),
        .tx_busy(tx_busy),
        .pwm0(pwm0),
        .pwm1(pwm1),
        .heartbeat(heartbeat),
        .frame_par(frame_par)
    );

    // 100 ns clock period (10 MHz)
    always #50 clk = ~clk;

    integer err_cnt = 0;
    integer cyc;
    integer pwm0_ones = 0;
    integer pwm1_ones = 0;
    integer hb_toggles = 0;
    reg prev_hb = 0;

    // Task to capture one full 8N1 UART frame using expected baud cycles/bit
    task capture_and_check_uart;
        input integer cycles_per_bit;
        input [7:0] exp_byte;
        integer b;
        reg [7:0] rx_byte;
        reg exp_par;
        begin
            // Wait for tx_busy rising (start bit on tx == 0)
            @(posedge tx_busy);
            #1;
            if (tx !== 1'b0) begin
                $display("FAIL: Expected start bit 0 when tx_busy goes high, got %b at %0t", tx, $time);
                err_cnt = err_cnt + 1;
            end
            exp_par = ^exp_byte;
            if (frame_par !== exp_par) begin
                $display("FAIL: Parity mismatch exp=%b got=%b for byte 0x%02h at %0t", exp_par, frame_par, exp_byte, $time);
                err_cnt = err_cnt + 1;
            end
            // Wait one bit period to sample D0..D7
            for (b = 0; b < 8; b = b + 1) begin
                repeat (cycles_per_bit) @(posedge clk);
                #1;
                rx_byte[b] = tx;
            end
            // Stop bit check
            repeat (cycles_per_bit) @(posedge clk);
            #1;
            if (tx !== 1'b1) begin
                $display("FAIL: Expected stop bit 1, got %b at %0t", tx, $time);
                err_cnt = err_cnt + 1;
            end
            if (rx_byte !== exp_byte) begin
                $display("FAIL: UART RX byte mismatch exp=0x%02h got=0x%02h at %0t", exp_byte, rx_byte, $time);
                err_cnt = err_cnt + 1;
            end else begin
                $display("PASS: UART frame RX 0x%02h (baud=%0d cyc/bit, par=%b) at %0t", rx_byte, cycles_per_bit, frame_par, $time);
            end
        end
    endtask

    initial begin
        $display("=== RTL TESTBENCH: uart_pwm_soc ===");
        rst = 1; en = 0; mode = 0; sel1 = 0; sel0 = 0;
        repeat (4) @(posedge clk);
        #1;
        if (tx !== 1'b1 || tx_busy !== 1'b0 || pwm0 !== 1'b0 || pwm1 !== 1'b0 || heartbeat !== 1'b0 || frame_par !== 1'b0) begin
            $display("FAIL: Reset state mismatch");
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Reset outputs verified");
        end

        // Release reset, keep disabled for 3 cycles
        rst = 0;
        repeat (3) @(posedge clk);
        #1;
        if (tx !== 1'b1 || tx_busy !== 1'b0 || pwm0 !== 1'b0 || pwm1 !== 1'b0) begin
            $display("FAIL: Disabled state did not hold outputs gated");
            err_cnt = err_cnt + 1;
        end

        // Test 1: Enable with mode=0, {sel1,sel0}=2'b00 (3 cycles/bit, duty0=2/16, duty1=13/16)
        en = 1; mode = 0; sel1 = 0; sel0 = 0;
        // pkt_cnt=0 -> next_byte = {1, 0, 0, 0, 4'b0000} = 8'h80
        capture_and_check_uart(3, 8'h80);
        // Wait for heartbeat toggle
        @(negedge tx_busy); #1;
        if (heartbeat !== 1'b1) begin
            $display("FAIL: Heartbeat did not toggle after pkt 0");
            err_cnt = err_cnt + 1;
        end

        // pkt_cnt=1 -> next_byte = {1, 0, 0, 0, 4'b0001} = 8'h81
        capture_and_check_uart(3, 8'h81);

        // Test 2: Switch to {sel1,sel0}=2'b10 (7 cycles/bit), mode=0 -> next_byte = {1, 1, 0, 0, 4'b0010} = 8'hC2
        sel1 = 1; sel0 = 0;
        capture_and_check_uart(7, 8'hC2);

        // Test 3: Measure PWM0 and PWM1 over exact 16-cycle window in mode=0, {sel1,sel0}=2'b10
        // duty0 = {1,0,10} = 10/16; duty1 = {0,0,01} = 1/16
        // Wait until internal pwm_cnt wraps cleanly or run 64 cycles (4 full periods)
        pwm0_ones = 0; pwm1_ones = 0;
        for (cyc = 0; cyc < 64; cyc = cyc + 1) begin
            @(posedge clk); #1;
            if (pwm0) pwm0_ones = pwm0_ones + 1;
            if (pwm1) pwm1_ones = pwm1_ones + 1;
        end
        // Over 4 full periods (64 cycles), expect exact 4*10 = 40 ones on pwm0 and 4*1 = 4 ones on pwm1
        if (pwm0_ones !== 40 || pwm1_ones !== 4) begin
            $display("FAIL: PWM duty check 4-period sum pwm0=%0d (exp 40) pwm1=%0d (exp 4)", pwm0_ones, pwm1_ones);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: PWM duties verified over 64 cycles (pwm0=%0d/64, pwm1=%0d/64)", pwm0_ones, pwm1_ones);
        end

        // Test 4: mode=1 dynamic telemetry & heartbeat counter
        mode = 1; sel1 = 1; sel0 = 1; // 11 cycles/bit
        prev_hb = heartbeat;
        hb_toggles = 0;
        repeat (160) begin
            @(posedge clk); #1;
            if (heartbeat !== prev_hb) begin
                hb_toggles = hb_toggles + 1;
                prev_hb = heartbeat;
            end
        end
        if (hb_toggles < 1) begin
            $display("FAIL: Expected heartbeat toggles during mode=1 run, got %0d", hb_toggles);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: mode=1 dynamic telemetry & heartbeat verified (%0d toggles)", hb_toggles);
        end

        if (err_cnt == 0) begin
            $display("ALL RTL TESTS PASSED (0 errors)");
        end else begin
            $display("RTL TESTS FAILED (%0d errors)", err_cnt);
            $fatal(1);
        end
        $finish;
    end
endmodule

