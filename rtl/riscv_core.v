// =============================================================================
// Module: riscv_core
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 001)
// Description: Multi-cycle RV32E processor core integrating the register file,
//              ALU, immediate generator, branch logic, and FSM control unit.
//              - Enforces 16-register RV32E architecture (x0-x15).
//              - Implements JALR with mandatory LSB zero-clearing.
//              - Synchronous active-high reset, reset PC = 0x00000000.
// Style: Fully synchronous, zero latches, Verilog-2001.
// =============================================================================

`timescale 1ns / 1ps

module riscv_core (
    input  wire        clk,
    input  wire        rst,

    // Instruction Memory Interface
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_data,

    // Data Memory Interface
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire        dmem_we,
    output wire        dmem_re,
    output wire [2:0]  dmem_funct3,
    input  wire [31:0] dmem_rdata,

    // Observability Outputs
    output wire [31:0] debug_pc,
    output wire [31:0] debug_x10
);

    // Architectural Registers
    reg [31:0] pc;
    reg [31:0] ir;
    reg [31:0] alu_reg;

    // Control Unit Signals
    wire [2:0] state;
    wire [3:0] alu_ctrl;
    wire [1:0] alu_src_a;
    wire [1:0] alu_src_b;
    wire [2:0] imm_src;
    wire       reg_write;
    wire [1:0] result_src;
    wire       mem_read;
    wire       mem_write;
    wire       pc_write;
    wire [1:0] pc_src;
    wire       is_branch;
    wire       is_illegal;
    wire       branch_taken;

    // Register File Signals
    wire [31:0] rdata1;
    wire [31:0] rdata2;
    wire [31:0] rf_debug_x10;
    reg  [31:0] wdata;

    // Immediate & ALU Signals
    wire [31:0] imm;
    reg  [31:0] alu_in_a;
    reg  [31:0] alu_in_b;
    wire [31:0] alu_result;
    wire        alu_zero;

    // -------------------------------------------------------------------------
    // Submodule Instantiations
    // -------------------------------------------------------------------------

    control_unit ctrl_u (
        .clk         (clk),
        .rst         (rst),
        .instr       (ir),
        .branch_taken(branch_taken),
        .state       (state),
        .alu_ctrl    (alu_ctrl),
        .alu_src_a   (alu_src_a),
        .alu_src_b   (alu_src_b),
        .imm_src     (imm_src),
        .reg_write   (reg_write),
        .result_src  (result_src),
        .mem_read    (mem_read),
        .mem_write   (mem_write),
        .pc_write    (pc_write),
        .pc_src      (pc_src),
        .is_branch   (is_branch),
        .is_illegal  (is_illegal)
    );

    register_file reg_file (
        .clk      (clk),
        .rst      (rst),
        .we       (reg_write),
        .raddr1   (ir[19:15]),
        .raddr2   (ir[24:20]),
        .waddr    (ir[11:7]),
        .wdata    (wdata),
        .rdata1   (rdata1),
        .rdata2   (rdata2),
        .debug_x10(rf_debug_x10)
    );

    imm_gen imm_u (
        .instr  (ir),
        .imm_src(imm_src),
        .imm    (imm)
    );

    branch_logic br_u (
        .funct3      (ir[14:12]),
        .rdata1      (rdata1),
        .rdata2      (rdata2),
        .is_branch   (is_branch),
        .branch_taken(branch_taken)
    );

    alu alu_u (
        .a       (alu_in_a),
        .b       (alu_in_b),
        .alu_ctrl(alu_ctrl),
        .result  (alu_result),
        .zero    (alu_zero)
    );

    // -------------------------------------------------------------------------
    // Datapath Multiplexers
    // -------------------------------------------------------------------------

    // ALU Source A Mux
    always @(*) begin
        case (alu_src_a)
            2'd0:    alu_in_a = rdata1;
            2'd1:    alu_in_a = pc;
            default: alu_in_a = 32'd0;
        endcase
    end

    // ALU Source B Mux
    always @(*) begin
        case (alu_src_b)
            2'd0:    alu_in_b = rdata2;
            2'd1:    alu_in_b = imm;
            2'd2:    alu_in_b = 32'd4;
            default: alu_in_b = 32'd0;
        endcase
    end

    // Register File Write Data Mux
    always @(*) begin
        case (result_src)
            2'd0:    wdata = alu_reg;
            2'd1:    wdata = dmem_rdata;
            2'd2:    wdata = imm; // LUI direct immediate
            default: wdata = alu_reg;
        endcase
    end

    // -------------------------------------------------------------------------
    // State-Dependent Pipeline Registers & PC Update
    // -------------------------------------------------------------------------

    always @(posedge clk) begin
        if (rst) begin
            pc      <= 32'h00000000;
            ir      <= 32'h00000013; // Reset to NOP (addi x0, x0, 0)
            alu_reg <= 32'h00000000;
        end else begin
            // In Fetch state, capture instruction from imem
            if (state == 3'd0) begin // S_FETCH
                ir <= imem_data;
            end

            // In Execute state, capture ALU output
            if (state == 3'd2) begin // S_EXECUTE
                alu_reg <= alu_result;
            end

            // PC update
            if (pc_write) begin
                case (pc_src)
                    2'd0: pc <= pc + 32'd4;
                    2'd1: pc <= pc + imm;                             // Branch or JAL target
                    2'd2: pc <= (rdata1 + imm) & 32'hFFFFFFFE;       // JALR target (LSB cleared!)
                    default: pc <= pc + 32'd4;
                endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // External Memory & Debug Interfaces
    // -------------------------------------------------------------------------

    assign imem_addr   = pc;
    assign dmem_addr   = (state == 3'd2) ? alu_result : alu_reg;
    assign dmem_wdata  = rdata2;
    assign dmem_we     = mem_write;
    assign dmem_re     = mem_read;
    assign dmem_funct3 = ir[14:12];

    assign debug_pc    = pc;
    assign debug_x10   = rf_debug_x10;

endmodule
