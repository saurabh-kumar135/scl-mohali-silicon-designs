// ============================================================================
// uart_pwm_soc.v — Programmable UART + Dual-Channel PWM Peripheral SoC
// Target: SCL 1.2 um C1D (frame2mmx2mm: 6 Inputs, 6 Outputs, 2 VDD, 2 VSS)
// Zero unused/constant pins, synchronous active-high reset, glitch-free
// registered outputs suitable for 2-metal OpenROAD v8 alternate-row P&R.
// ============================================================================
module uart_pwm_soc (
    input  wire clk,        // PAD2_OUT  (DIP Pin 8)
    input  wire rst,        // PAD4_OUT  (DIP Pin 10) - active-high sync reset
    input  wire en,         // PAD12_OUT (DIP Pin 6)  - global peripheral enable
    input  wire mode,       // PAD6_OUT  (DIP Pin 14) - 0: fixed preset + seq telemetry, 1: dynamic PWM sweep
    input  wire sel0,       // PAD8_OUT  (DIP Pin 16) - config select bit 0 (baud & duty preset)
    input  wire sel1,       // PAD10_OUT (DIP Pin 2)  - config select bit 1 (baud & duty preset)
    output wire tx,         // PAD1      (DIP Pin 7)  - 8N1 serial UART TX
    output wire tx_busy,    // PAD3      (DIP Pin 9)  - UART frame active flag
    output wire pwm0,       // PAD5      (DIP Pin 11) - Channel 0 4-bit hardware PWM
    output wire pwm1,       // PAD7      (DIP Pin 15) - Channel 1 4-bit hardware PWM
    output wire heartbeat,  // PAD9      (DIP Pin 1)  - Bring-up heartbeat / frame toggle
    output wire frame_par   // PAD11     (DIP Pin 3)  - Even parity of active UART byte
);

    // ------------------------------------------------------------------------
    // Internal state registers
    // ------------------------------------------------------------------------
    reg [3:0] baud_cnt;
    reg [3:0] bit_state;    // 0: idle/gap, 1: start(0), 2..9: D0..D7, 10: stop(1)
    reg [7:0] tx_shift;
    reg [3:0] pkt_cnt;
    reg [3:0] pwm_cnt;

    reg tx_r;
    reg tx_busy_r;
    reg pwm0_r;
    reg pwm1_r;
    reg heartbeat_r;
    reg frame_par_r;

    // ------------------------------------------------------------------------
    // Programmable baud divider terminal count:
    //   {sel1, sel0} == 2'b00 -> 2  (3 cycles/bit)
    //   {sel1, sel0} == 2'b01 -> 4  (5 cycles/bit)
    //   {sel1, sel0} == 2'b10 -> 6  (7 cycles/bit)
    //   {sel1, sel0} == 2'b11 -> 10 (11 cycles/bit)
    // ------------------------------------------------------------------------
    wire [3:0] baud_limit = ({sel1, sel0} == 2'b00) ? 4'd2  :
                            ({sel1, sel0} == 2'b01) ? 4'd4  :
                            ({sel1, sel0} == 2'b10) ? 4'd6  : 4'd10;

    wire baud_tick = (baud_cnt == baud_limit);

    // Next UART payload byte: {~pkt_cnt[3], sel1, sel0, mode, pkt_cnt[3:0]}
    wire [7:0] next_byte = {~pkt_cnt[3], sel1, sel0, mode, pkt_cnt};

    // Programmable dual PWM duty targets (0..15)
    wire [3:0] duty0 = mode ? pkt_cnt : {sel1, sel0, 2'b10};
    wire [3:0] duty1 = mode ? ~pkt_cnt : {~sel1, sel0, 2'b01};

    // Glitch-free registered outputs
    assign tx        = tx_r;
    assign tx_busy   = tx_busy_r;
    assign pwm0      = pwm0_r;
    assign pwm1      = pwm1_r;
    assign heartbeat = heartbeat_r;
    assign frame_par = frame_par_r;

    always @(posedge clk) begin
        if (rst) begin
            baud_cnt    <= 4'd0;
            bit_state   <= 4'd0;
            tx_shift    <= 8'd0;
            pkt_cnt     <= 4'd0;
            pwm_cnt     <= 4'd0;
            tx_r        <= 1'b1;
            tx_busy_r   <= 1'b0;
            pwm0_r      <= 1'b0;
            pwm1_r      <= 1'b0;
            heartbeat_r <= 1'b0;
            frame_par_r <= 1'b0;
        end else if (!en) begin
            baud_cnt  <= 4'd0;
            bit_state <= 4'd0;
            tx_r      <= 1'b1;
            tx_busy_r <= 1'b0;
            pwm0_r    <= 1'b0;
            pwm1_r    <= 1'b0;
        end else begin
            // ----------------------------------------------------------------
            // Dual-Channel 4-bit PWM Generator
            // ----------------------------------------------------------------
            pwm_cnt <= pwm_cnt + 4'd1;
            pwm0_r  <= (pwm_cnt < duty0);
            pwm1_r  <= (pwm_cnt < duty1);

            // ----------------------------------------------------------------
            // Baud Counter + 8N1 UART TX FSM
            // ----------------------------------------------------------------
            if (baud_tick) begin
                baud_cnt <= 4'd0;
                case (bit_state)
                    4'd0: begin
                        // Idle/gap -> launch next frame with start bit 0
                        bit_state   <= 4'd1;
                        tx_shift    <= next_byte;
                        tx_r        <= 1'b0;
                        tx_busy_r   <= 1'b1;
                        frame_par_r <= ^next_byte;
                    end
                    4'd1, 4'd2, 4'd3, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8: begin
                        // Shift out D0..D7 LSB-first
                        tx_r      <= tx_shift[0];
                        tx_shift  <= {1'b0, tx_shift[7:1]};
                        bit_state <= bit_state + 4'd1;
                    end
                    4'd9: begin
                        // Stop bit 1
                        tx_r      <= 1'b1;
                        bit_state <= 4'd10;
                    end
                    default: begin
                        // Frame done: inter-frame idle mark, advance packet & heartbeat
                        tx_r        <= 1'b1;
                        tx_busy_r   <= 1'b0;
                        bit_state   <= 4'd0;
                        pkt_cnt     <= pkt_cnt + 4'd1;
                        heartbeat_r <= ~heartbeat_r;
                    end
                endcase
            end else begin
                baud_cnt <= baud_cnt + 4'd1;
            end
        end
    end

endmodule
