// =============================================================================
// Module: riscv_top
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Top-level chip integration tying the RV32E processor core
//              with parameterized Harvard instruction and data memory arrays.
//              This is the synthesis top for the downstream physical flow.
// Style: Pure structural and synchronous integration, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module riscv_top #(
    parameter IMEM_DEPTH = 64,
    parameter DMEM_DEPTH = 64
)(
    input  wire        clk,
    input  wire        rst,
    output wire [31:0] debug_pc,
    output wire [31:0] debug_x10
);

    // Instruction Memory Wires
    wire [31:0] imem_addr;
    wire [31:0] imem_data;

    // Data Memory Wires
    wire [31:0] dmem_addr;
    wire [31:0] dmem_wdata;
    wire        dmem_we;
    wire        dmem_re;
    wire [2:0]  dmem_funct3;
    wire [31:0] dmem_rdata;

    // Core Instantiation
    riscv_core core (
        .clk        (clk),
        .rst        (rst),
        .imem_addr  (imem_addr),
        .imem_data  (imem_data),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_we    (dmem_we),
        .dmem_re    (dmem_re),
        .dmem_funct3(dmem_funct3),
        .dmem_rdata (dmem_rdata),
        .debug_pc   (debug_pc),
        .debug_x10  (debug_x10)
    );

    // Instruction Memory Instantiation
    instruction_memory #(
        .DEPTH(IMEM_DEPTH)
    ) imem (
        .clk        (clk),
        .addr       (imem_addr),
        .instruction(imem_data)
    );

    // Data Memory Instantiation
    data_memory #(
        .DEPTH(DMEM_DEPTH)
    ) dmem (
        .clk   (clk),
        .rst   (rst),
        .addr  (dmem_addr),
        .wdata (dmem_wdata),
        .we    (dmem_we),
        .re    (dmem_re),
        .funct3(dmem_funct3),
        .rdata (dmem_rdata)
    );

endmodule
