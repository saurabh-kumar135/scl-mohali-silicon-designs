// =============================================================================
// Module: control_unit
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Multi-cycle FSM control unit decoding RV32E instructions,
//              enforcing RV32E architectural constraints (registers x0-x15 only),
//              and generating datapath control signals.
// Style: Synchronous state machine with pure combinational decode, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module control_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] instr,
    input  wire        branch_taken,

    // State indicators
    output reg  [2:0]  state,

    // Datapath control signals
    output reg  [3:0]  alu_ctrl,
    output reg  [1:0]  alu_src_a, // 0: rdata1, 1: pc, 2: 0
    output reg  [1:0]  alu_src_b, // 0: rdata2, 1: imm, 2: 4
    output reg  [2:0]  imm_src,
    output reg         reg_write,
    output reg  [1:0]  result_src, // 0: alu_out, 1: dmem_data, 2: imm_u
    output reg         mem_read,
    output reg         mem_write,
    output reg         pc_write,
    output reg  [1:0]  pc_src,    // 0: pc+4, 1: branch/jal target, 2: jalr target
    output reg         is_branch,
    output wire        is_illegal
);

    // FSM States
    localparam S_FETCH     = 3'd0;
    localparam S_DECODE    = 3'd1;
    localparam S_EXECUTE   = 3'd2;
    localparam S_MEM       = 3'd3;
    localparam S_WRITEBACK = 3'd4;

    // RISC-V Major Opcodes
    localparam OPC_OP     = 7'b0110011; // R-type
    localparam OPC_OP_IMM = 7'b0010011; // I-type ALU
    localparam OPC_LOAD   = 7'b0000011; // Loads
    localparam OPC_STORE  = 7'b0100011; // Stores
    localparam OPC_BRANCH = 7'b1100011; // Branches
    localparam OPC_JAL    = 7'b1101111; // JAL
    localparam OPC_JALR   = 7'b1100111; // JALR
    localparam OPC_LUI    = 7'b0110111; // LUI
    localparam OPC_AUIPC  = 7'b0010111; // AUIPC
    localparam OPC_SYSTEM = 7'b1110011; // ECALL, EBREAK, CSR (NOP in this core)
    localparam OPC_FENCE  = 7'b0001111; // FENCE (NOP in this core)

    // ALU Operation Codes
    localparam ALU_ADD  = 4'b0000;
    localparam ALU_SUB  = 4'b0001;
    localparam ALU_SLL  = 4'b0010;
    localparam ALU_SLT  = 4'b0011;
    localparam ALU_SLTU = 4'b0100;
    localparam ALU_XOR  = 4'b0101;
    localparam ALU_SRL  = 4'b0110;
    localparam ALU_SRA  = 4'b0111;
    localparam ALU_OR   = 4'b1000;
    localparam ALU_AND  = 4'b1001;

    // Immediate Format Selectors
    localparam IMM_I = 3'b000;
    localparam IMM_S = 3'b001;
    localparam IMM_B = 3'b010;
    localparam IMM_U = 3'b011;
    localparam IMM_J = 3'b100;

    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];
    wire [4:0] rd     = instr[11:7];
    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];

    // RV32E Legal Register Checks (only x0-x15 are valid architectural registers)
    wire rd_valid  = (rd  <= 5'd15);
    wire rs1_valid = (rs1 <= 5'd15);
    wire rs2_valid = (rs2 <= 5'd15);

    reg illegal_reg;
    always @(*) begin
        case (opcode)
            OPC_OP:     illegal_reg = (!rd_valid || !rs1_valid || !rs2_valid);
            OPC_OP_IMM: illegal_reg = (!rd_valid || !rs1_valid);
            OPC_LOAD:   illegal_reg = (!rd_valid || !rs1_valid);
            OPC_STORE:  illegal_reg = (!rs1_valid || !rs2_valid);
            OPC_BRANCH: illegal_reg = (!rs1_valid || !rs2_valid);
            OPC_JAL:    illegal_reg = (!rd_valid);
            OPC_JALR:   illegal_reg = (!rd_valid || !rs1_valid);
            OPC_LUI:    illegal_reg = (!rd_valid);
            OPC_AUIPC:  illegal_reg = (!rd_valid);
            OPC_SYSTEM,
            OPC_FENCE:  illegal_reg = 1'b0; // Treated as architectural NOP
            default:    illegal_reg = 1'b1; // Unrecognized opcode
        endcase
    end

    assign is_illegal = illegal_reg;

    // FSM State Transition
    reg [2:0] next_state;
    always @(posedge clk) begin
        if (rst)
            state <= S_FETCH;
        else
            state <= next_state;
    end

    // Next State Logic
    always @(*) begin
        case (state)
            S_FETCH: begin
                next_state = S_DECODE;
            end

            S_DECODE: begin
                if (is_illegal || opcode == OPC_SYSTEM || opcode == OPC_FENCE)
                    next_state = S_FETCH; // Advance PC and fetch next instruction (NOP behavior)
                else
                    next_state = S_EXECUTE;
            end

            S_EXECUTE: begin
                case (opcode)
                    OPC_BRANCH: next_state = S_FETCH;
                    OPC_LOAD,
                    OPC_STORE:  next_state = S_MEM;
                    default:    next_state = S_WRITEBACK; // ALU, LUI, AUIPC, JAL, JALR
                endcase
            end

            S_MEM: begin
                if (opcode == OPC_LOAD)
                    next_state = S_WRITEBACK;
                else
                    next_state = S_FETCH; // STORE completes in S_MEM
            end

            S_WRITEBACK: begin
                next_state = S_FETCH;
            end

            default: next_state = S_FETCH;
        endcase
    end

    // Control Output Logic
    always @(*) begin
        // Safe default assignments
        alu_ctrl   = ALU_ADD;
        alu_src_a  = 2'd0;
        alu_src_b  = 2'd0;
        imm_src    = IMM_I;
        reg_write  = 1'b0;
        result_src = 2'd0;
        mem_read   = 1'b0;
        mem_write  = 1'b0;
        pc_write   = 1'b0;
        pc_src     = 2'd0;
        is_branch  = 1'b0;

        case (state)
            S_FETCH: begin
                // In fetch, instruction memory is addressed by PC
            end

            S_DECODE: begin
                if (is_illegal || opcode == OPC_SYSTEM || opcode == OPC_FENCE) begin
                    // NOP: step PC to next instruction
                    pc_write = 1'b1;
                    pc_src   = 2'd0; // pc + 4
                end
            end

            S_EXECUTE: begin
                case (opcode)
                    OPC_OP: begin // R-type ALU
                        alu_src_a = 2'd0; // rdata1
                        alu_src_b = 2'd0; // rdata2
                        case (funct3)
                            3'b000: alu_ctrl = (funct7[5]) ? ALU_SUB : ALU_ADD;
                            3'b001: alu_ctrl = ALU_SLL;
                            3'b010: alu_ctrl = ALU_SLT;
                            3'b011: alu_ctrl = ALU_SLTU;
                            3'b100: alu_ctrl = ALU_XOR;
                            3'b101: alu_ctrl = (funct7[5]) ? ALU_SRA : ALU_SRL;
                            3'b110: alu_ctrl = ALU_OR;
                            3'b111: alu_ctrl = ALU_AND;
                        endcase
                    end

                    OPC_OP_IMM: begin // I-type ALU
                        alu_src_a = 2'd0; // rdata1
                        alu_src_b = 2'd1; // imm_i
                        imm_src   = IMM_I;
                        case (funct3)
                            3'b000: alu_ctrl = ALU_ADD;
                            3'b001: alu_ctrl = ALU_SLL;
                            3'b010: alu_ctrl = ALU_SLT;
                            3'b011: alu_ctrl = ALU_SLTU;
                            3'b100: alu_ctrl = ALU_XOR;
                            3'b101: alu_ctrl = (funct7[5]) ? ALU_SRA : ALU_SRL;
                            3'b110: alu_ctrl = ALU_OR;
                            3'b111: alu_ctrl = ALU_AND;
                        endcase
                    end

                    OPC_LOAD: begin
                        alu_src_a = 2'd0; // rdata1
                        alu_src_b = 2'd1; // imm_i
                        imm_src   = IMM_I;
                        alu_ctrl  = ALU_ADD;
                        mem_read  = 1'b1;
                    end

                    OPC_STORE: begin
                        alu_src_a = 2'd0; // rdata1
                        alu_src_b = 2'd1; // imm_s
                        imm_src   = IMM_S;
                        alu_ctrl  = ALU_ADD;
                    end

                    OPC_BRANCH: begin
                        is_branch = 1'b1;
                        imm_src   = IMM_B;
                        pc_write  = 1'b1;
                        pc_src    = (branch_taken) ? 2'd1 : 2'd0; // 1: pc + imm_b, 0: pc + 4
                    end

                    OPC_LUI: begin
                        imm_src    = IMM_U;
                        result_src = 2'd2; // imm_u
                    end

                    OPC_AUIPC: begin
                        alu_src_a = 2'd1; // pc
                        alu_src_b = 2'd1; // imm_u
                        imm_src   = IMM_U;
                        alu_ctrl  = ALU_ADD;
                    end

                    OPC_JAL: begin
                        alu_src_a = 2'd1; // pc
                        alu_src_b = 2'd2; // 4
                        alu_ctrl  = ALU_ADD; // return address = pc + 4
                        imm_src   = IMM_J;
                    end

                    OPC_JALR: begin
                        alu_src_a = 2'd1; // pc
                        alu_src_b = 2'd2; // 4
                        alu_ctrl  = ALU_ADD; // return address = pc + 4
                        imm_src   = IMM_I;
                    end
                endcase
            end

            S_MEM: begin
                if (opcode == OPC_STORE) begin
                    mem_write = 1'b1;
                    pc_write  = 1'b1;
                    pc_src    = 2'd0; // pc + 4
                end else if (opcode == OPC_LOAD) begin
                    mem_read  = 1'b1;
                end
            end

            S_WRITEBACK: begin
                reg_write = (rd != 5'd0) && rd_valid;
                pc_write  = 1'b1;

                case (opcode)
                    OPC_LOAD: begin
                        result_src = 2'd1; // dmem_rdata
                        pc_src     = 2'd0; // pc + 4
                    end
                    OPC_LUI: begin
                        imm_src    = IMM_U;
                        result_src = 2'd2; // imm_u
                        pc_src     = 2'd0; // pc + 4
                    end
                    OPC_JAL: begin
                        result_src = 2'd0; // pc + 4
                        pc_src     = 2'd1; // pc + imm_j
                        imm_src    = IMM_J;
                    end
                    OPC_JALR: begin
                        result_src = 2'd0; // pc + 4
                        pc_src     = 2'd2; // (rs1 + imm_i) & ~1
                        imm_src    = IMM_I;
                    end
                    default: begin // ALU, AUIPC
                        result_src = 2'd0; // alu_out
                        pc_src     = 2'd0; // pc + 4
                    end
                endcase
            end
        endcase
    end

endmodule
