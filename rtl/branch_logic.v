// =============================================================================
// Module: branch_logic
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Branch evaluation unit supporting all 6 RISC-V conditional
//              branches (BEQ, BNE, BLT, BGE, BLTU, BGEU) with precise
//              signed vs unsigned comparisons.
// Style: Pure combinational logic, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module branch_logic (
    input  wire [2:0]  funct3,
    input  wire [31:0] rdata1,
    input  wire [31:0] rdata2,
    input  wire        is_branch,
    output reg         branch_taken
);

    localparam BR_BEQ  = 3'b000;
    localparam BR_BNE  = 3'b001;
    localparam BR_BLT  = 3'b100;
    localparam BR_BGE  = 3'b101;
    localparam BR_BLTU = 3'b110;
    localparam BR_BGEU = 3'b111;

    always @(*) begin
        if (!is_branch) begin
            branch_taken = 1'b0;
        end else begin
            case (funct3)
                BR_BEQ:  branch_taken = (rdata1 == rdata2);
                BR_BNE:  branch_taken = (rdata1 != rdata2);
                BR_BLT:  branch_taken = ($signed(rdata1) < $signed(rdata2));
                BR_BGE:  branch_taken = ($signed(rdata1) >= $signed(rdata2));
                BR_BLTU: branch_taken = (rdata1 < rdata2);
                BR_BGEU: branch_taken = (rdata1 >= rdata2);
                default: branch_taken = 1'b0;
            endcase
        end
    end

endmodule
