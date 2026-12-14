// =============================================================================
// Module: data_memory
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Parameterized synchronous data memory array (Harvard).
//              Default depth: 64 words (256 bytes).
//              Supports LW, SW, and sub-word accesses: LB, LBU, LH, LHU, SB, SH.
//              Zero initial blocks inside synthesizable module.
// Style: Synchronous write and read, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module data_memory #(
    parameter DEPTH = 64
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] addr,
    input  wire [31:0] wdata,
    input  wire        we,
    input  wire        re,
    input  wire [2:0]  funct3,
    output reg  [31:0] rdata
);

    reg [31:0] mem [0:DEPTH-1];
    wire [$clog2(DEPTH)-1:0] word_idx = addr[31:2];

    reg [1:0]  addr_byte_offset;
    reg [2:0]  funct3_reg;
    reg [31:0] raw_word;

    // Synchronous memory write with byte-level masking
    always @(posedge clk) begin
        if (we) begin
            case (funct3)
                3'b000: begin // SB (Store Byte)
                    case (addr[1:0])
                        2'b00: mem[word_idx][7:0]   <= wdata[7:0];
                        2'b01: mem[word_idx][15:8]  <= wdata[7:0];
                        2'b10: mem[word_idx][23:16] <= wdata[7:0];
                        2'b11: mem[word_idx][31:24] <= wdata[7:0];
                    endcase
                end
                3'b001: begin // SH (Store Halfword)
                    if (addr[1] == 1'b0)
                        mem[word_idx][15:0]  <= wdata[15:0];
                    else
                        mem[word_idx][31:16] <= wdata[15:0];
                end
                3'b010: begin // SW (Store Word)
                    mem[word_idx] <= wdata;
                end
                default: mem[word_idx] <= wdata;
            endcase
        end
    end

    // Synchronous memory read register
    always @(posedge clk) begin
        if (rst) begin
            raw_word         <= 32'd0;
            addr_byte_offset <= 2'b00;
            funct3_reg       <= 3'b000;
        end else if (re) begin
            raw_word         <= mem[word_idx];
            addr_byte_offset <= addr[1:0];
            funct3_reg       <= funct3;
        end
    end

    // Combinational alignment and sign/zero-extension for read data
    always @(*) begin
        case (funct3_reg)
            3'b000: begin // LB (Load Byte, sign-extended)
                case (addr_byte_offset)
                    2'b00: rdata = {{24{raw_word[7]}},  raw_word[7:0]};
                    2'b01: rdata = {{24{raw_word[15]}}, raw_word[15:8]};
                    2'b10: rdata = {{24{raw_word[23]}}, raw_word[23:16]};
                    2'b11: rdata = {{24{raw_word[31]}}, raw_word[31:24]};
                endcase
            end
            3'b001: begin // LH (Load Halfword, sign-extended)
                if (addr_byte_offset[1] == 1'b0)
                    rdata = {{16{raw_word[15]}}, raw_word[15:0]};
                else
                    rdata = {{16{raw_word[31]}}, raw_word[31:16]};
            end
            3'b010: begin // LW (Load Word)
                rdata = raw_word;
            end
            3'b100: begin // LBU (Load Byte Unsigned)
                case (addr_byte_offset)
                    2'b00: rdata = {24'd0, raw_word[7:0]};
                    2'b01: rdata = {24'd0, raw_word[15:8]};
                    2'b10: rdata = {24'd0, raw_word[23:16]};
                    2'b11: rdata = {24'd0, raw_word[31:24]};
                endcase
            end
            3'b101: begin // LHU (Load Halfword Unsigned)
                if (addr_byte_offset[1] == 1'b0)
                    rdata = {16'd0, raw_word[15:0]};
                else
                    rdata = {16'd0, raw_word[31:16]};
            end
            default: rdata = raw_word;
        endcase
    end

endmodule
