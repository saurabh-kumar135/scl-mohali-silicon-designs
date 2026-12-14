// Ultra-Compact Bit-Serial 32-bit RV32E Microcontroller SoC for SCL 1.2um C1D (frame5mmx5mm, 44-pin)
// 1-bit rotating register file (x0..x4, 5 32-bit RV32E regs), 1-bit ALU, shared EA/shift register.
module riscv_tiny (
    input  wire       clk,
    input  wire       rst,
    input  wire       run_en,
    input  wire       step_pulse,
    input  wire       ext_bus_en,
    input  wire       rom_prog_sel,
    input  wire       irq,
    input  wire [2:0] dbg_sel,
    input  wire [3:0] gpio_in,
    input  wire [7:0] bus_rdata,
    output wire [7:0] bus_addr,
    output wire [7:0] bus_wdata,
    output wire       bus_we,
    output wire       bus_rd,
    output wire       halted,
    output wire       trap,
    output wire       pc_lsb,
    output wire       heartbeat
);

    localparam [2:0]
        S_FETCH   = 3'd0,
        S_EXEC    = 3'd1,
        S_SHIFT   = 3'd2,
        S_WB32    = 3'd3,
        S_MEM     = 3'd4,
        S_HALT    = 3'd5;

    reg [2:0]  state;
    reg [4:0]  bit_cnt;
    reg [11:0] pc;
    reg [31:0] ir;
    reg [31:0] sh_ea;
    reg [4:0]  shamt;
    reg [7:0]  mem_byte;
    reg [7:0]  gpio_out;
    reg [7:0]  last_alu;
    reg [1:0]  cycle_lo;
    reg        cin_r;
    reg        eq_r;
    reg        slt_res_r;
    reg        halted_r;
    reg        trap_r;
    reg        step_d;
    reg        bus_we_r;
    reg        bus_rd_r;
    reg        bus_wait_r;
    reg        wb_is_slt_r;
    reg        load_sign_r;
    reg [7:0]  bus_addr_r;
    reg [7:0]  bus_wdata_reg;

    // Rotating bit-serial 32-bit registers x1..x4 (x0 hardwired 0)
    reg [31:0] rf [1:4];

    wire tick = run_en | (step_pulse & ~step_d);

    wire [6:0] opcode = ir[6:0];
    wire [2:0] rd     = ir[9:7];
    wire [2:0] funct3 = ir[14:12];
    wire [2:0] rs1    = ir[17:15];
    wire [2:0] rs2    = ir[22:20];
    wire [6:0] funct7 = ir[31:25];

    wire is_lui    = (opcode == 7'b0110111);
    wire is_auipc  = (opcode == 7'b0010111);
    wire is_jal    = (opcode == 7'b1101111);
    wire is_jalr   = (opcode == 7'b1100111);
    wire is_branch = (opcode == 7'b1100011);
    wire is_load   = (opcode == 7'b0000011);
    wire is_store  = (opcode == 7'b0100011);
    wire is_opimm  = (opcode == 7'b0010011);
    wire is_op     = (opcode == 7'b0110011);
    wire is_sys    = (opcode == 7'b1110011);

    wire [11:0] imm_i12 = ir[31:20];
    wire [11:0] imm_s12 = {ir[31:25], ir[11:7]};
    wire [11:0] imm_b12 = {ir[7], ir[30:25], ir[11:8], 1'b0};
    wire [11:0] imm_j12 = {ir[19:12], ir[20], ir[30:21], 1'b0};

    // Compact dual-program internal RV32E Boot ROM (0x00..0x2C)
    reg [31:0] rom_word;
    always @(*) begin
        if (!rom_prog_sel) begin
            case (pc[5:2])
                4'd0:  rom_word = 32'h00000093; // addi x1, x0, 0
                4'd1:  rom_word = 32'h00100113; // addi x2, x0, 1
                4'd2:  rom_word = 32'h00500193; // addi x3, x0, 5
                4'd3:  rom_word = 32'h00208233; // add  x4, x1, x2
                4'd4:  rom_word = 32'h00010093; // addi x1, x2, 0
                4'd5:  rom_word = 32'h00020113; // addi x2, x4, 0
                4'd6:  rom_word = 32'hfff18193; // addi x3, x3, -1
                4'd7:  rom_word = 32'hfe0198e3; // bne  x3, x0, -16
                4'd8:  rom_word = 32'h40110233; // sub  x4, x2, x1    (8-5=3)
                4'd9:  rom_word = 32'h09f24213; // xori x4, x4, 0x9f  (3^0x9f=0x9c)
                4'd10: rom_word = 32'h00220233; // add  x4, x4, x2    (0x9c+8=0xA4)
                4'd11: rom_word = 32'h00126213; // ori  x4, x4, 1     (0xA4|1=0xA5)
                4'd12: rom_word = 32'h0e402e23; // sw   x4, 0xFC(x0)
                default: rom_word = 32'h00100073; // ebreak
            endcase
        end else begin
            case (pc[5:2])
                4'd0:  rom_word = 32'h10002103; // lw   x2, 0x100(x0) (x2 = {28'b0, gpio_in})
                4'd1:  rom_word = 32'hf8000193; // addi x3, x0, -128
                4'd2:  rom_word = 32'h4021d193; // srai x3, x3, 2
                4'd3:  rom_word = 32'h0ff1f193; // andi x3, x3, 0xff
                4'd4:  rom_word = 32'h002181b3; // add  x3, x3, x2
                4'd5:  rom_word = 32'h008000ef; // jal  x1, +8        (x1 = 0x18, skips pc=0x18)
                4'd6:  rom_word = 32'h00100193; // addi x3, x0, 1     (skipped!)
                4'd7:  rom_word = 32'h08302023; // sw   x3, 0x80(x0)  (imm=0x080: [11:5]=0x04,[4:0]=0 -> 0x08302023)
                4'd8:  rom_word = 32'h08002203; // lw   x4, 0x80(x0)
                4'd9:  rom_word = 32'h0e402e23; // sw   x4, 0xFC(x0)  (0000111_00100_00000_010_11100_0100011 = 0x0E402E23)
                default: rom_word = 32'h00100073; // ebreak
            endcase
        end
    end

    // Single-bit RF readers (rf[r][0] is ALWAYS the current bit — zero bidx mux!)
    wire rs1_bit = (rs1 == 3'd0 || rs1 > 3'd4) ? 1'b0 : rf[rs1][0];
    wire rs2_bit = (rs2 == 3'd0 || rs2 > 3'd4) ? 1'b0 : rf[rs2][0];

    wire [11:0] pc_plus4 = {pc[11:2] + 10'd1, 2'b00};
    wire pc_bit  = (bit_cnt < 5'd12) ? pc[bit_cnt[3:0]] : 1'b0;
    wire pc4_bit = (bit_cnt < 5'd12) ? pc_plus4[bit_cnt[3:0]] : 1'b0;

    wire [11:0] imm_lo12 = is_store ? imm_s12 : imm_i12;
    reg imm_bit;
    always @(*) begin
        if (is_lui || is_auipc) begin
            imm_bit = (bit_cnt < 5'd12) ? 1'b0 : ir[bit_cnt];
        end else begin
            imm_bit = (bit_cnt < 5'd12) ? imm_lo12[bit_cnt[3:0]] : ir[31];
        end
    end

    wire alu_a = is_auipc ? pc_bit : (is_lui ? 1'b0 : rs1_bit);
    wire alu_b = (is_op || is_branch) ? rs2_bit : imm_bit;

    wire is_sub_op = (is_op && (funct3 == 3'b000) && funct7[5]) ||
                     is_branch ||
                     ((is_op || is_opimm) && (funct3 == 3'b010 || funct3 == 3'b011));
    wire c_in = (bit_cnt == 5'd0) ? is_sub_op : cin_r;
    wire [1:0] add_bit = {1'b0, alu_a} + {1'b0, is_sub_op ? ~alu_b : alu_b} + {1'b0, c_in};

    reg logic_bit;
    always @(*) begin
        if (is_lui)
            logic_bit = imm_bit;
        else if (is_jal || is_jalr)
            logic_bit = pc4_bit;
        else if ((is_op || is_opimm) && funct3 == 3'b100)
            logic_bit = alu_a ^ alu_b;
        else if ((is_op || is_opimm) && funct3 == 3'b110)
            logic_bit = alu_a | alu_b;
        else if ((is_op || is_opimm) && funct3 == 3'b111)
            logic_bit = alu_a & alu_b;
        else
            logic_bit = add_bit[0];
    end

    wire is_shift_op = (is_op || is_opimm) && (funct3 == 3'b001 || funct3 == 3'b101);
    wire is_slt_op   = (is_op || is_opimm) && (funct3 == 3'b010 || funct3 == 3'b011);
    wire do_rd_write_in_exec = is_lui || is_auipc || is_jal || is_jalr ||
                               ((is_op || is_opimm) && !is_shift_op && !is_slt_op);

    wire cur_eq  = ((bit_cnt == 5'd0) ? 1'b1 : eq_r) && (alu_a == alu_b);
    wire cur_ltu = ~add_bit[1];
    wire cur_lts = (alu_a != alu_b) ? alu_a : ~add_bit[1];

    reg branch_take;
    always @(*) begin
        case (funct3)
            3'b000: branch_take = cur_eq;
            3'b001: branch_take = ~cur_eq;
            3'b100: branch_take = cur_lts;
            3'b101: branch_take = ~cur_lts;
            3'b110: branch_take = cur_ltu;
            3'b111: branch_take = ~cur_ltu;
            default: branch_take = 1'b0;
        endcase
    end

    // Shift/writeback enable signals per register x1..x7
    wire exec_active = tick && (state == S_EXEC) &&
                       (is_lui || is_auipc || is_jal || is_jalr || is_branch || is_load || is_store || is_opimm || is_op);
    wire load_ext_phase = !funct3[1] && (funct3[0] ? bit_cnt[4] : (bit_cnt[4:3] != 2'd0));
    wire mem_shift_load_step = tick && (state == S_MEM) && is_load &&
                               ((sh_ea[15:0] == 16'h0100) || load_ext_phase || (bit_cnt[2:0] != 3'd0) || bus_wait_r);
    wire mem_shift_store_step = tick && (state == S_MEM) && is_store;
    wire wb32_step = tick && (state == S_WB32);

    wire load_gpio_bit = (bit_cnt < 5'd4) ? gpio_in[bit_cnt[1:0]] : 1'b0;
    wire load_mem_bit  = (sh_ea[15:0] == 16'h0100) ? load_gpio_bit :
                         load_ext_phase           ? (funct3[2] ? 1'b0 : load_sign_r) :
                         (bit_cnt[2:0] == 3'd0 ? bus_rdata[0] : mem_byte[0]);
    wire wb32_bit = wb_is_slt_r ? ((bit_cnt == 5'd0) ? slt_res_r : 1'b0) : sh_ea[0];

    always @(posedge clk) begin
        if (rst) begin
            state         <= S_FETCH;
            bit_cnt       <= 5'd0;
            pc            <= 12'h000;
            gpio_out      <= 8'b0;
            cycle_lo      <= 2'd0;
            halted_r      <= 1'b0;
            trap_r        <= 1'b0;
            step_d        <= 1'b0;
            bus_we_r      <= 1'b0;
            bus_rd_r      <= 1'b0;
            bus_wait_r    <= 1'b0;
            bus_addr_r    <= 8'b0;
            bus_wdata_reg <= 8'b0;
            last_alu      <= 8'b0;
            load_sign_r   <= 1'b0;
        end else begin
            step_d   <= step_pulse;
            bus_we_r <= 1'b0;
            bus_rd_r <= 1'b0;

            // Clean rotating 1-bit shift register updates for x1..x4
            if (exec_active) begin
                if (do_rd_write_in_exec && (rd == 3'd1)) rf[1] <= {logic_bit, rf[1][31:1]};
                else if ((rs1 == 3'd1) || ((is_op || is_branch) && (rs2 == 3'd1))) rf[1] <= {rf[1][0], rf[1][31:1]};
                if (do_rd_write_in_exec && (rd == 3'd2)) rf[2] <= {logic_bit, rf[2][31:1]};
                else if ((rs1 == 3'd2) || ((is_op || is_branch) && (rs2 == 3'd2))) rf[2] <= {rf[2][0], rf[2][31:1]};
                if (do_rd_write_in_exec && (rd == 3'd3)) rf[3] <= {logic_bit, rf[3][31:1]};
                else if ((rs1 == 3'd3) || ((is_op || is_branch) && (rs2 == 3'd3))) rf[3] <= {rf[3][0], rf[3][31:1]};
                if (do_rd_write_in_exec && (rd == 3'd4)) rf[4] <= {logic_bit, rf[4][31:1]};
                else if ((rs1 == 3'd4) || ((is_op || is_branch) && (rs2 == 3'd4))) rf[4] <= {rf[4][0], rf[4][31:1]};
            end else if (wb32_step) begin
                if (rd == 3'd1) rf[1] <= {wb32_bit, rf[1][31:1]};
                if (rd == 3'd2) rf[2] <= {wb32_bit, rf[2][31:1]};
                if (rd == 3'd3) rf[3] <= {wb32_bit, rf[3][31:1]};
                if (rd == 3'd4) rf[4] <= {wb32_bit, rf[4][31:1]};
            end else if (mem_shift_load_step) begin
                if (rd == 3'd1) rf[1] <= {load_mem_bit, rf[1][31:1]};
                if (rd == 3'd2) rf[2] <= {load_mem_bit, rf[2][31:1]};
                if (rd == 3'd3) rf[3] <= {load_mem_bit, rf[3][31:1]};
                if (rd == 3'd4) rf[4] <= {load_mem_bit, rf[4][31:1]};
            end else if (mem_shift_store_step) begin
                if (rs2 == 3'd1) rf[1] <= {rf[1][0], rf[1][31:1]};
                if (rs2 == 3'd2) rf[2] <= {rf[2][0], rf[2][31:1]};
                if (rs2 == 3'd3) rf[3] <= {rf[3][0], rf[3][31:1]};
                if (rs2 == 3'd4) rf[4] <= {rf[4][0], rf[4][31:1]};
            end

            if (tick) begin
                if (!halted_r)
                    cycle_lo <= cycle_lo + 2'd1;

                case (state)
                    S_FETCH: begin
                        if (!ext_bus_en && (pc[11:6] == 6'd0)) begin
                            ir      <= rom_word;
                            bit_cnt <= 5'd0;
                            cin_r   <= 1'b0;
                            state   <= S_EXEC;
                        end else if (!bus_wait_r) begin
                            bus_rd_r   <= 1'b1;
                            bus_addr_r <= {pc[7:2], bit_cnt[1:0]};
                            bus_wait_r <= 1'b1;
                        end else begin
                            bus_wait_r <= 1'b0;
                            ir         <= {bus_rdata, ir[31:8]};
                            if (bit_cnt[1:0] == 2'd3) begin
                                bit_cnt <= 5'd0;
                                cin_r   <= 1'b0;
                                state   <= S_EXEC;
                            end else begin
                                bit_cnt <= bit_cnt + 5'd1;
                            end
                        end
                    end

                    S_EXEC: begin
                        if (is_sys) begin
                            halted_r <= 1'b1;
                            trap_r   <= (ir[20] == 1'b0);
                            state    <= S_HALT;
                        end else if (!(is_lui || is_auipc || is_jal || is_jalr || is_branch || is_load || is_store || is_opimm || is_op)) begin
                            halted_r <= 1'b1;
                            trap_r   <= 1'b1;
                            state    <= S_HALT;
                        end else begin
                            cin_r    <= add_bit[1];
                            eq_r     <= cur_eq;
                            if (bit_cnt < 5'd8)
                                last_alu <= {logic_bit, last_alu[7:1]};

                            if (is_shift_op)
                                sh_ea <= {rs1_bit, sh_ea[31:1]};
                            else
                                sh_ea <= {add_bit[0], sh_ea[31:1]};

                            if (bit_cnt < 5'd5)
                                shamt[bit_cnt[2:0]] <= is_op ? rs2_bit : ir[5'd20 + bit_cnt];

                            if (bit_cnt == 5'd31) begin
                                bit_cnt   <= 5'd0;
                                slt_res_r <= funct3[0] ? cur_ltu : cur_lts;
                                if (is_slt_op) begin
                                    wb_is_slt_r <= 1'b1;
                                    state       <= S_WB32;
                                end else if (is_shift_op) begin
                                    wb_is_slt_r <= 1'b0;
                                    state       <= S_SHIFT;
                                end else if (is_load || is_store) begin
                                    bus_wait_r <= 1'b0;
                                    state      <= S_MEM;
                                end else begin
                                    if (is_jal)
                                        pc <= pc + imm_j12;
                                    else if (is_jalr)
                                        pc <= {sh_ea[12:2], 1'b0};
                                    else if (is_branch && branch_take)
                                        pc <= pc + imm_b12;
                                    else
                                        pc <= pc_plus4;
                                    state <= S_FETCH;
                                end
                            end else begin
                                bit_cnt <= bit_cnt + 5'd1;
                            end
                        end
                    end

                    S_SHIFT: begin
                        if (shamt == 5'd0) begin
                            bit_cnt <= 5'd0;
                            state   <= S_WB32;
                        end else begin
                            shamt <= shamt - 5'd1;
                            if (funct3 == 3'b001)
                                sh_ea <= {sh_ea[30:0], 1'b0};
                            else
                                sh_ea <= {funct7[5] ? sh_ea[31] : 1'b0, sh_ea[31:1]};
                        end
                    end

                    S_WB32: begin
                        if (!wb_is_slt_r)
                            sh_ea <= {1'b0, sh_ea[31:1]};
                        if (bit_cnt < 5'd8)
                            last_alu <= {wb32_bit, last_alu[7:1]};
                        if (bit_cnt == 5'd31) begin
                            bit_cnt <= 5'd0;
                            pc      <= pc_plus4;
                            state   <= S_FETCH;
                        end else begin
                            bit_cnt <= bit_cnt + 5'd1;
                        end
                    end

                    S_MEM: begin
                        if (is_store) begin
                            mem_byte <= {rs2_bit, mem_byte[7:1]};
                            if ((bit_cnt[2:0] == 3'd7) && (funct3[1] || (!bit_cnt[4] && (funct3[0] || (bit_cnt[4:3] == 2'd0))))) begin
                                bus_we_r      <= 1'b1;
                                bus_addr_r    <= sh_ea[7:0] + {6'b0, bit_cnt[4:3]};
                                bus_wdata_reg <= {rs2_bit, mem_byte[7:1]};
                                if ((sh_ea[7:0] == 8'hFC) && (bit_cnt[4:3] == 2'd0))
                                    gpio_out <= {rs2_bit, mem_byte[7:1]};
                            end
                            if (bit_cnt == 5'd31) begin
                                bit_cnt <= 5'd0;
                                pc      <= pc_plus4;
                                state   <= S_FETCH;
                            end else begin
                                bit_cnt <= bit_cnt + 5'd1;
                            end
                        end else if (sh_ea[15:0] == 16'h0100) begin
                            if (bit_cnt == 5'd31) begin
                                bit_cnt <= 5'd0;
                                pc      <= pc_plus4;
                                state   <= S_FETCH;
                            end else begin
                                bit_cnt <= bit_cnt + 5'd1;
                            end
                        end else if (!bus_wait_r && !load_ext_phase && (bit_cnt[2:0] == 3'd0)) begin
                            bus_rd_r   <= 1'b1;
                            bus_addr_r <= sh_ea[7:0] + {6'b0, bit_cnt[4:3]};
                            bus_wait_r <= 1'b1;
                        end else begin
                            if (bus_wait_r) begin
                                bus_wait_r <= 1'b0;
                                mem_byte   <= {1'b0, bus_rdata[7:1]};
                            end else begin
                                mem_byte   <= {1'b0, mem_byte[7:1]};
                            end
                            if (funct3[0] ? (bit_cnt == 5'd15) : (bit_cnt == 5'd7))
                                load_sign_r <= mem_byte[0];
                            if (bit_cnt == 5'd31) begin
                                bit_cnt <= 5'd0;
                                pc      <= pc_plus4;
                                state   <= S_FETCH;
                            end else begin
                                bit_cnt <= bit_cnt + 5'd1;
                            end
                        end
                    end

                    S_HALT: begin
                        if (irq && !trap_r) begin
                            halted_r <= 1'b0;
                            bit_cnt  <= 5'd0;
                            pc       <= 12'h040;
                            state    <= S_FETCH;
                        end
                    end

                    default: state <= S_FETCH;
                endcase
            end
        end
    end

    reg [7:0] dbg_byte;
    always @(*) begin
        case (dbg_sel)
            3'd0: dbg_byte = bus_wdata_reg;
            3'd1: dbg_byte = gpio_out;
            3'd2: dbg_byte = pc[7:0];
            3'd3: dbg_byte = last_alu;
            3'd4: dbg_byte = rf[1][7:0];
            3'd5: dbg_byte = rf[2][7:0];
            3'd6: dbg_byte = rf[3][7:0];
            3'd7: dbg_byte = {2'b0, state, cycle_lo, halted_r};
        endcase
    end

    assign bus_addr  = bus_addr_r;
    assign bus_wdata = (dbg_sel == 3'd0) ? bus_wdata_reg : dbg_byte;
    assign bus_we    = bus_we_r;
    assign bus_rd    = bus_rd_r;
    assign halted    = halted_r;
    assign trap      = trap_r;
    assign pc_lsb    = pc[2];
    assign heartbeat = cycle_lo[1];

endmodule
