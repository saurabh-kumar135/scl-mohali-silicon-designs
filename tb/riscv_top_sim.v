// =============================================================================
// Module: riscv_top_sim
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I (Simulation Only)
// Project: RV32E Core (Task 002)
// Description: Simulation-only top-level wrapper instantiating riscv_core,
//              imem_ram_model (with $readmemh support), and data_memory.
//              Used for running programmatic hex test suites (Suites 1-4, 6-8).
// Style: Structural Verilog-2001. Kept strictly in tb/.
// =============================================================================

`timescale 1ns / 1ps

module riscv_top_sim #(
    parameter IMEM_DEPTH = 64,
    parameter DMEM_DEPTH = 64
)(
    input  wire        clk,
    input  wire        rst,
    output wire [31:0] debug_pc,
    output wire [31:0] debug_x10
);

    // Core <-> Instruction Memory Interconnect
    wire [31:0] imem_addr;
    wire [31:0] imem_data;

    // Core <-> Data Memory Interconnect
    wire [31:0] dmem_addr;
    wire [31:0] dmem_wdata;
    wire [31:0] dmem_rdata;
    wire        dmem_we;
    wire        dmem_re;
    wire [2:0]  dmem_funct3;

    // Instantiate RV32E Core
    riscv_core core (
        .clk        (clk),
        .rst        (rst),
        .imem_addr  (imem_addr),
        .imem_data  (imem_data),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_rdata (dmem_rdata),
        .dmem_we    (dmem_we),
        .dmem_re    (dmem_re),
        .dmem_funct3(dmem_funct3),
        .debug_pc   (debug_pc),
        .debug_x10  (debug_x10)
    );

    // Instantiate Simulation RAM Instruction Memory
    imem_ram_model #(
        .DEPTH(IMEM_DEPTH)
    ) imem (
        .clk        (clk),
        .addr       (imem_addr),
        .instruction(imem_data)
    );

    // Instantiate Synthesizable Data Memory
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
