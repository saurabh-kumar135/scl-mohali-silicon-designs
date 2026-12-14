// =============================================================================
// Module: imm_gen
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Immediate Generator decoding and sign-extending I, S, B, U, J
//              format immediates per the RISC-V specification.
// Style: Pure combinational logic, default assignment to 0, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module imm_gen (
    input  wire [31:0] instr,
    input  wire [2:0]  imm_src,
    output reg  [31:0] imm
);

    // Immediate format selectors
    localparam IMM_I = 3'b000; // I-type (ALU imm, Loads, JALR)
    localparam IMM_S = 3'b001; // S-type (Stores)
    localparam IMM_B = 3'b010; // B-type (Conditional branches)
    localparam IMM_U = 3'b011; // U-type (LUI, AUIPC)
    localparam IMM_J = 3'b100; // J-type (JAL)

    always @(*) begin
        case (imm_src)
            IMM_I: imm = {{20{instr[31]}}, instr[31:20]};
            IMM_S: imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            IMM_B: imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            IMM_U: imm = {instr[31:12], 12'b0};
            IMM_J: imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default: imm = 32'd0;
        endcase
    end

endmodule
