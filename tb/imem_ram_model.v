// =============================================================================
// Module: imem_ram_model
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I (Simulation Only)
// Project: RV32E Core (Task 002)
// Description: Simulation-only instruction memory RAM model with $readmemh
//              support. Kept strictly in tb/ to keep rtl/ 100% synthesizable.
// Style: Combinational read, loaded hierarchically or via $readmemh.
// =============================================================================

`timescale 1ns / 1ps

module imem_ram_model #(
    parameter DEPTH = 64
)(
    input  wire        clk,
    input  wire [31:0] addr,
    output wire [31:0] instruction
);

    // Memory array
    reg [31:0] mem [0:DEPTH-1];

    // Word address calculation (aligned to 4-byte boundaries)
    wire [$clog2(DEPTH)-1:0] word_idx = addr[31:2];

    assign instruction = mem[word_idx];

endmodule
