// =============================================================================
// Module: register_file
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 004c)
// Description: Synthesizable RV32E register file containing 15 physical registers
//              (x1-x15) as individually named 32-bit registers (r1..r15) with NO array.
//              - x0 has no storage (hardwired to zero in the read mux tree).
//              - Registers x16-x31 do not exist: read mux tree forces zero when raddr[4]=1.
//              - Read ports: Hand-built binary mux tree on raddr[3:0] over 16 leaves:
//                  * Leaf 0 = 32'd0 (x0)
//                  * Leaves 1..15 = r1..r15
//                  * Result forced to 32'd0 when raddr[4] is 1.
//              - Synchronous reset on all 15 registers.
//              - Factored clock enable infers exactly 480 $_SDFFCE_PN0P_ flip-flops.
//              - debug_x10 directly exposes r10.
// Style: Pure synchronous write, combinational read, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module register_file (
    input  wire        clk,
    input  wire        rst,
    input  wire        we,
    input  wire [4:0]  raddr1,
    input  wire [4:0]  raddr2,
    input  wire [4:0]  waddr,
    input  wire [31:0] wdata,
    output wire [31:0] rdata1,
    output wire [31:0] rdata2,
    output wire [31:0] debug_x10
);

    // 15 individually named 32-bit architectural registers (NO array)
    reg [31:0] r1;
    reg [31:0] r2;
    reg [31:0] r3;
    reg [31:0] r4;
    reg [31:0] r5;
    reg [31:0] r6;
    reg [31:0] r7;
    reg [31:0] r8;
    reg [31:0] r9;
    reg [31:0] r10;
    reg [31:0] r11;
    reg [31:0] r12;
    reg [31:0] r13;
    reg [31:0] r14;
    reg [31:0] r15;

    // Synchronous write and reset with clock enable priority
    always @(posedge clk) begin
        if (we && (waddr == 5'd1)) begin
            if (!rst) r1 <= wdata;
            else r1 <= 32'd0;
        end else if (rst) begin
            r1 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd2)) begin
            if (!rst) r2 <= wdata;
            else r2 <= 32'd0;
        end else if (rst) begin
            r2 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd3)) begin
            if (!rst) r3 <= wdata;
            else r3 <= 32'd0;
        end else if (rst) begin
            r3 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd4)) begin
            if (!rst) r4 <= wdata;
            else r4 <= 32'd0;
        end else if (rst) begin
            r4 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd5)) begin
            if (!rst) r5 <= wdata;
            else r5 <= 32'd0;
        end else if (rst) begin
            r5 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd6)) begin
            if (!rst) r6 <= wdata;
            else r6 <= 32'd0;
        end else if (rst) begin
            r6 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd7)) begin
            if (!rst) r7 <= wdata;
            else r7 <= 32'd0;
        end else if (rst) begin
            r7 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd8)) begin
            if (!rst) r8 <= wdata;
            else r8 <= 32'd0;
        end else if (rst) begin
            r8 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd9)) begin
            if (!rst) r9 <= wdata;
            else r9 <= 32'd0;
        end else if (rst) begin
            r9 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd10)) begin
            if (!rst) r10 <= wdata;
            else r10 <= 32'd0;
        end else if (rst) begin
            r10 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd11)) begin
            if (!rst) r11 <= wdata;
            else r11 <= 32'd0;
        end else if (rst) begin
            r11 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd12)) begin
            if (!rst) r12 <= wdata;
            else r12 <= 32'd0;
        end else if (rst) begin
            r12 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd13)) begin
            if (!rst) r13 <= wdata;
            else r13 <= 32'd0;
        end else if (rst) begin
            r13 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd14)) begin
            if (!rst) r14 <= wdata;
            else r14 <= 32'd0;
        end else if (rst) begin
            r14 <= 32'd0;
        end
    end

    always @(posedge clk) begin
        if (we && (waddr == 5'd15)) begin
            if (!rst) r15 <= wdata;
            else r15 <= 32'd0;
        end else if (rst) begin
            r15 <= 32'd0;
        end
    end

    // -------------------------------------------------------------------------
    // Read Port 1: Hand-built binary mux tree on raddr1[3:0] over 16 leaves.
    // Leaf 0 = 32'd0 (x0), leaves 1..15 = r1..r15.
    // Result forced to 32'd0 when raddr1[4] is 1.
    // -------------------------------------------------------------------------
    wire [31:0] p1_l0_1   = raddr1[0] ? r1  : 32'd0;
    wire [31:0] p1_l2_3   = raddr1[0] ? r3  : r2;
    wire [31:0] p1_l4_5   = raddr1[0] ? r5  : r4;
    wire [31:0] p1_l6_7   = raddr1[0] ? r7  : r6;
    wire [31:0] p1_l8_9   = raddr1[0] ? r9  : r8;
    wire [31:0] p1_l10_11 = raddr1[0] ? r11 : r10;
    wire [31:0] p1_l12_13 = raddr1[0] ? r13 : r12;
    wire [31:0] p1_l14_15 = raddr1[0] ? r15 : r14;

    wire [31:0] p1_l0_3   = raddr1[1] ? p1_l2_3   : p1_l0_1;
    wire [31:0] p1_l4_7   = raddr1[1] ? p1_l6_7   : p1_l4_5;
    wire [31:0] p1_l8_11  = raddr1[1] ? p1_l10_11 : p1_l8_9;
    wire [31:0] p1_l12_15 = raddr1[1] ? p1_l14_15 : p1_l12_13;

    wire [31:0] p1_l0_7   = raddr1[2] ? p1_l4_7   : p1_l0_3;
    wire [31:0] p1_l8_15  = raddr1[2] ? p1_l12_15 : p1_l8_11;

    wire [31:0] p1_l0_15  = raddr1[3] ? p1_l8_15  : p1_l0_7;

    assign rdata1 = raddr1[4] ? 32'd0 : p1_l0_15;

    // -------------------------------------------------------------------------
    // Read Port 2: Hand-built binary mux tree on raddr2[3:0] over 16 leaves.
    // Leaf 0 = 32'd0 (x0), leaves 1..15 = r1..r15.
    // Result forced to 32'd0 when raddr2[4] is 1.
    // -------------------------------------------------------------------------
    wire [31:0] p2_l0_1   = raddr2[0] ? r1  : 32'd0;
    wire [31:0] p2_l2_3   = raddr2[0] ? r3  : r2;
    wire [31:0] p2_l4_5   = raddr2[0] ? r5  : r4;
    wire [31:0] p2_l6_7   = raddr2[0] ? r7  : r6;
    wire [31:0] p2_l8_9   = raddr2[0] ? r9  : r8;
    wire [31:0] p2_l10_11 = raddr2[0] ? r11 : r10;
    wire [31:0] p2_l12_13 = raddr2[0] ? r13 : r12;
    wire [31:0] p2_l14_15 = raddr2[0] ? r15 : r14;

    wire [31:0] p2_l0_3   = raddr2[1] ? p2_l2_3   : p2_l0_1;
    wire [31:0] p2_l4_7   = raddr2[1] ? p2_l6_7   : p2_l4_5;
    wire [31:0] p2_l8_11  = raddr2[1] ? p2_l10_11 : p2_l8_9;
    wire [31:0] p2_l12_15 = raddr2[1] ? p2_l14_15 : p2_l12_13;

    wire [31:0] p2_l0_7   = raddr2[2] ? p2_l4_7   : p2_l0_3;
    wire [31:0] p2_l8_15  = raddr2[2] ? p2_l12_15 : p2_l8_11;

    wire [31:0] p2_l0_15  = raddr2[3] ? p2_l8_15  : p2_l0_7;

    assign rdata2 = raddr2[4] ? 32'd0 : p2_l0_15;

    // Direct debug output for register x10 (r10)
    assign debug_x10 = r10;

endmodule
