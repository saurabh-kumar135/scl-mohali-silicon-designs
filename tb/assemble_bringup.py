#!/usr/bin/env python3
"""
assemble_bringup.py — 256-word Bring-up ROM Generator for RV32E Core
Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
Project: RV32E Core (Task 003 Sensitive 256-word ROM, Stage B1b)

Generates:
  1. rom/bringup.hex (Commented disassembly listing)
  2. rtl/instruction_memory.v (Synthesizable combinational ROM, 256 words)
  3. tb/rom_params.vh (Verilog header with PASS_HALT_PC and FAIL_HALT_PC)

Comprehensive Coverage (Part A2 & Amendments 1-8, Stage B1b):
  - R-type: ADD, SUB, SLL, SRL (with neg operand 0xFFFFFFF0), SRA (with neg operand, verified against -4),
            SLT vs SLTU (with neg operand), AND, OR, XOR
  - I-type ALU: ADDI, ANDI, ORI, XORI, SLLI, SRLI (neg operand), SRAI (neg operand, verified against -4),
                SLTI & SLTIU (neg operand and neg immediate)
  - Branches: All 6 branches (BEQ, BNE, BLT, BGE, BLTU, BGEU), both taken & not-taken,
              forward and backward, with distinct forward offsets (8, 12, 16, 20, 24, 28)
              filled with trap instructions and landing counter verification (kills M30)
  - Upper & Jump: LUI, AUIPC (checked value), JAL (link checked), JALR (link checked,
                  LSB clearing proof with bit 0 set, rd == rs1 case)
  - Memory: SW, LW, SB (offsets 0..3), SH (offsets 0, 2 with visible memory modification and constant checks,
            plus preservation verification of untouched halfword killing M32),
            LB & LBU (sign bit set & clear), LH & LHU (sign bit set & clear), dynamic negative offset (4 - test_id),
            store-then-load
  - x0: Non-vacuous test (addi x0, x0, 99 -> sltiu xN, x0, 1 -> addi xN, xN, -1 -> bne xN, x0, fail),
        load into x0, JAL/JALR into x0.
"""

import sys
import os

def encode_r(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def encode_i(imm, rs1, funct3, rd, opcode=0x13):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode

def encode_load(imm, rs1, funct3, rd):
    return encode_i(imm, rs1, funct3, rd, opcode=0x03)

def encode_jalr(imm, rs1, funct3, rd):
    return encode_i(imm, rs1, funct3, rd, opcode=0x67)

def encode_s(imm, rs2, rs1, funct3=0x2, opcode=0x23):
    imm_11_5 = (imm >> 5) & 0x7F
    imm_4_0 = imm & 0x1F
    return (imm_11_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (imm_4_0 << 7) | opcode

def encode_b(imm, rs2, rs1, funct3, opcode=0x63):
    imm12 = (imm >> 12) & 1
    imm11 = (imm >> 11) & 1
    imm10_5 = (imm >> 5) & 0x3F
    imm4_1 = (imm >> 1) & 0xF
    return (imm12 << 31) | (imm10_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (imm4_1 << 8) | (imm11 << 7) | opcode

def encode_u(imm20, rd, opcode=0x37):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | opcode

def encode_j(imm, rd, opcode=0x6F):
    imm20 = (imm >> 20) & 1
    imm10_1 = (imm >> 1) & 0x3FF
    imm11 = (imm >> 11) & 1
    imm19_12 = (imm >> 12) & 0xFF
    return (imm20 << 31) | (imm10_1 << 21) | (imm11 << 20) | (imm19_12 << 12) | (rd << 7) | opcode

class Program:
    def __init__(self):
        self.instructions = []
        self.labels = {}
        self.current_pc = 0

    def label(self, name):
        self.labels[name] = self.current_pc

    def add(self, mnemonic, emit_fn, comment=""):
        inst = {
            'pc': self.current_pc,
            'mnemonic': mnemonic,
            'emit_fn': emit_fn,
            'comment': comment
        }
        self.instructions.append(inst)
        self.current_pc += 4

    def r_type(self, mnemonic, funct7, rs2, rs1, funct3, rd, comment=""):
        self.add(mnemonic, lambda pc: encode_r(funct7, rs2, rs1, funct3, rd), comment)

    def i_type(self, mnemonic, imm, rs1, funct3, rd, comment=""):
        self.add(mnemonic, lambda pc: encode_i(imm, rs1, funct3, rd), comment)

    def load(self, mnemonic, imm, rs1, funct3, rd, comment=""):
        self.add(mnemonic, lambda pc: encode_load(imm, rs1, funct3, rd), comment)

    def jalr(self, mnemonic, imm, rs1, funct3, rd, comment=""):
        self.add(mnemonic, lambda pc: encode_jalr(imm, rs1, funct3, rd), comment)

    def s_type(self, mnemonic, imm, rs2, rs1, funct3, comment=""):
        self.add(mnemonic, lambda pc: encode_s(imm, rs2, rs1, funct3), comment)

    def b_type(self, mnemonic, target_label, rs1, rs2, funct3, comment=""):
        def emit(pc):
            target = self.labels[target_label]
            offset = target - pc
            return encode_b(offset, rs2, rs1, funct3)
        self.add(mnemonic, emit, comment)

    def u_type(self, mnemonic, imm20, rd, opcode=0x37, comment=""):
        self.add(mnemonic, lambda pc: encode_u(imm20, rd, opcode), comment)

    def j_type(self, mnemonic, target_label, rd, comment=""):
        def emit(pc):
            target = self.labels[target_label]
            offset = target - pc
            return encode_j(offset, rd)
        self.add(mnemonic, emit, comment)

p = Program()

# ==============================================================================
# TEST 1: R-type ADD, SUB, AND, OR, XOR (x14 = 1)
# ==============================================================================
p.i_type("addi x14, x0, 1", 1, 0, 0, 14, "Test 1: R-type ADD, SUB, AND, OR, XOR")
p.i_type("addi x1, x0, 15", 15, 0, 0, 1, "x1 = 15")
p.i_type("addi x2, x0, 25", 25, 0, 0, 2, "x2 = 25")
p.r_type("add  x3, x1, x2", 0, 2, 1, 0, 3, "x3 = 15 + 25 = 40")
p.r_type("sub  x4, x3, x1", 0x20, 1, 3, 0, 4, "x4 = 40 - 15 = 25")
p.b_type("bne  x4, x2, fail", "fail", 4, 2, 1, "Verify ADD & SUB")
p.r_type("and  x5, x1, x2", 0, 2, 1, 7, 5, "x5 = 15 & 25 = 9")
p.r_type("or   x6, x1, x2", 0, 2, 1, 6, 6, "x6 = 15 | 25 = 31")
p.r_type("xor  x7, x1, x2", 0, 2, 1, 4, 7, "x7 = 15 ^ 25 = 22")
p.r_type("add  x8, x5, x7", 0, 7, 5, 0, 8, "x8 = 9 + 22 = 31")
p.b_type("bne  x8, x6, fail", "fail", 8, 6, 1, "Verify AND, OR, XOR (9+22 == 31)")

# ==============================================================================
# TEST 2: R-type Shifts: SLL, SRL (neg operand), SRA (neg operand, checked with -4) (x14 = 2)
# ==============================================================================
p.i_type("addi x14, x0, 2", 2, 0, 0, 14, "Test 2: R-type Shifts (SLL, SRL neg, SRA neg)")
p.i_type("addi x1, x0, -16", -16, 0, 0, 1, "x1 = 0xFFFFFFF0 (-16)")
p.i_type("addi x2, x0, 2", 2, 0, 0, 2, "x2 = 2")
p.r_type("srl  x3, x1, x2", 0, 2, 1, 5, 3, "x3 = 0xFFFFFFF0 >> 2 = 0x3FFFFFFC (SRL)")
p.r_type("slt  x4, x3, x0", 0, 0, 3, 2, 4, "x3 < 0? 0 for SRL, 1 for SRA")
p.b_type("bne  x4, x0, fail", "fail", 4, 0, 1, "Verify SRL positive output")
p.i_type("addi x15, x0, -4", -4, 0, 0, 15, "x15 = -4 (expected SRA output)")
p.r_type("sra  x5, x1, x2", 0x20, 2, 1, 5, 5, "x5 = 0xFFFFFFF0 >>> 2 = -4 (SRA)")
p.b_type("bne  x5, x15, fail", "fail", 5, 15, 1, "Verify SRA output equals -4 exactly (kills M02)")
p.r_type("sll  x6, x5, x2", 0, 2, 5, 1, 6, "x6 = -4 << 2 = -16 (SLL)")
p.b_type("bne  x6, x1, fail", "fail", 6, 1, 1, "Verify SRA & SLL (-4 << 2 == -16)")

# ==============================================================================
# TEST 3: R-type SLT vs SLTU (signed vs unsigned with negative operand) (x14 = 3)
# ==============================================================================
p.i_type("addi x14, x0, 3", 3, 0, 0, 14, "Test 3: SLT vs SLTU (signed vs unsigned)")
p.i_type("addi x1, x0, -1", -1, 0, 0, 1, "x1 = -1 (0xFFFFFFFF)")
p.i_type("addi x2, x0, 1", 1, 0, 0, 2, "x2 = 1")
p.r_type("slt  x3, x1, x2", 0, 2, 1, 2, 3, "x3 = (-1 < 1) = 1 (signed SLT)")
p.r_type("sltu x4, x1, x2", 0, 2, 1, 3, 4, "x4 = (0xFFFFFFFF < 1) = 0 (unsigned SLTU)")
p.b_type("bne  x3, x2, fail", "fail", 3, 2, 1, "Verify SLT signed")
p.b_type("bne  x4, x0, fail", "fail", 4, 0, 1, "Verify SLTU unsigned")

# ==============================================================================
# TEST 4: I-type ALU: ADDI, ANDI, ORI, XORI (x14 = 4)
# ==============================================================================
p.i_type("addi x14, x0, 4", 4, 0, 0, 14, "Test 4: I-type ALU (ADDI, ANDI, ORI, XORI)")
p.i_type("addi x1, x0, 42", 42, 0, 0, 1, "x1 = 42")
p.i_type("andi x2, x1, 15", 15, 1, 7, 2, "x2 = 42 & 15 = 10")
p.i_type("ori  x3, x2, 5", 5, 2, 6, 3, "x3 = 10 | 5 = 15")
p.i_type("xori x4, x3, 9", 9, 3, 4, 4, "x4 = 15 ^ 9 = 6")
p.i_type("addi x4, x4, -6", -6, 4, 0, 4, "x4 = 6 - 6 = 0")
p.b_type("bne  x4, x0, fail", "fail", 4, 0, 1, "Verify ANDI, ORI, XORI")

# ==============================================================================
# TEST 5: I-type Shifts: SLLI, SRLI (neg operand), SRAI (neg operand, checked with -4) (x14 = 5)
# ==============================================================================
p.i_type("addi x14, x0, 5", 5, 0, 0, 14, "Test 5: I-type Shifts (SLLI, SRLI, SRAI)")
p.i_type("addi x1, x0, -16", -16, 0, 0, 1, "x1 = 0xFFFFFFF0 (-16)")
p.i_type("srli x2, x1, 2", 2, 1, 5, 2, "x2 = 0xFFFFFFF0 >> 2 = 0x3FFFFFFC (SRLI)")
p.r_type("slt  x3, x2, x0", 0, 0, 2, 2, 3, "x2 < 0? 0 for SRLI, 1 for SRAI")
p.b_type("bne  x3, x0, fail", "fail", 3, 0, 1, "Verify SRLI positive output")
p.i_type("srai x4, x1, 2", 0x400 | 2, 1, 5, 4, "x4 = 0xFFFFFFF0 >>> 2 = -4 (SRAI)")
p.b_type("bne  x4, x15, fail", "fail", 4, 15, 1, "Verify SRAI output equals -4 exactly (kills M18)")
p.i_type("slli x5, x4, 2", 2, 4, 1, 5, "x5 = -4 << 2 = -16 (SLLI)")
p.b_type("bne  x5, x1, fail", "fail", 5, 1, 1, "Verify SRAI & SLLI (-4 << 2 == -16)")

# ==============================================================================
# TEST 6: SLTI and SLTIU with negative operand and negative immediate (-5) (x14 = 6)
# ==============================================================================
p.i_type("addi x14, x0, 6", 6, 0, 0, 14, "Test 6: SLTI and SLTIU with negative immediate")
p.i_type("addi x1, x0, -10", -10, 0, 0, 1, "x1 = -10 (0xFFFFFFF6)")
p.i_type("slti x2, x1, -5", -5, 1, 2, 2, "x2 = (-10 < -5) = 1")
p.i_type("sltiu x3, x1, -5", -5, 1, 3, 3, "x3 = (0xFFFFFFF6 < 0xFFFFFFFB) = 1")
p.b_type("bne  x2, x3, fail", "fail", 2, 3, 1, "Verify SLTI == SLTIU for -10 vs -5")
p.i_type("addi x4, x0, 10", 10, 0, 0, 4, "x4 = 10")
p.i_type("slti x5, x4, -5", -5, 4, 2, 5, "x5 = (10 < -5) = 0")
p.b_type("bne  x5, x0, fail", "fail", 5, 0, 1, "Verify SLTI pos vs neg imm (10 < -5 == 0)")
p.i_type("sltiu x6, x4, -5", -5, 4, 3, 6, "x6 = (10 < 0xFFFFFFFB) = 1")
p.b_type("bne  x6, x2, fail", "fail", 6, 2, 1, "Verify SLTIU pos vs neg imm (10 < unsigned -5 == 1)")

# ==============================================================================
# TEST 7: ALL 6 Branches with distinct forward offsets 8, 12, 16, 20, 24, 28 (kills M30)
# ==============================================================================
p.i_type("addi x14, x0, 7", 7, 0, 0, 14, "Test 7: All 6 Branches")
p.i_type("addi x1, x0, -10", -10, 0, 0, 1, "x1 = -10")
p.i_type("addi x2, x0, 10", 10, 0, 0, 2, "x2 = 10")

# 1. Initialize landing counter x13 = 0 (before not-taken branches)
p.i_type("addi x13, x0, 0", 0, 0, 0, 13, "x13 = 0 (forward landing counter)")

# 6 Not-taken branches
p.b_type("beq  x1, x2, fail", "fail", 1, 2, 0, "BEQ -10 == 10 not taken")
p.b_type("bne  x1, x1, fail", "fail", 1, 1, 1, "BNE -10 != -10 not taken")
p.b_type("bge  x1, x2, fail", "fail", 1, 2, 5, "BGE -10 >= 10 not taken")
p.b_type("blt  x2, x1, fail", "fail", 2, 1, 4, "BLT 10 < -10 not taken")
p.b_type("bltu x1, x2, fail", "fail", 1, 2, 6, "BLTU 0xFFFFFFF6 < 10 not taken")
p.b_type("bgeu x2, x1, fail", "fail", 2, 1, 7, "BGEU 10 >= 0xFFFFFFF6 not taken")

# 6 Taken forward branches with DISTINCT offsets 8, 12, 16, 20, 24, 28
# Branch 1: BNE offset 8 (skips 1 slot)
p.b_type("bne  x1, x2, b_bne", "b_bne", 1, 2, 1, "BNE -10 != 10 (offset +8)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BNE slot 1")
p.label("b_bne")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 1: x13 = 1")

# Branch 2: BEQ offset 12 (skips 2 slots)
p.b_type("beq  x1, x1, b_beq", "b_beq", 1, 1, 0, "BEQ -10 == -10 (offset +12)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BEQ slot 1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BEQ slot 2")
p.label("b_beq")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 2: x13 = 2")

# Branch 3: BLT offset 16 (skips 3 slots)
p.b_type("blt  x1, x2, b_blt", "b_blt", 1, 2, 4, "BLT -10 < 10 (offset +16)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLT slot 1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLT slot 2")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLT slot 3")
p.label("b_blt")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 3: x13 = 3")

# Branch 4: BGE offset 20 (skips 4 slots)
p.b_type("bge  x2, x1, b_bge", "b_bge", 2, 1, 5, "BGE 10 >= -10 (offset +20)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGE slot 1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGE slot 2")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGE slot 3")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGE slot 4")
p.label("b_bge")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 4: x13 = 4")

# Branch 5: BLTU offset 24 (skips 5 slots)
p.b_type("bltu x2, x1, b_bltu", "b_bltu", 2, 1, 6, "BLTU 10 < 0xFFFFFFF6 (offset +24)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLTU slot 1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLTU slot 2")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLTU slot 3")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLTU slot 4")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BLTU slot 5")
p.label("b_bltu")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 5: x13 = 5")

# Branch 6: BGEU offset 28 (skips 6 slots)
p.b_type("bgeu x1, x2, b_bgeu", "b_bgeu", 1, 2, 7, "BGEU 0xFFFFFFF6 >= 10 (offset +28)")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 2")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 3")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 4")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 5")
p.j_type("jal  x0, fail", "fail", 0, "Trap: BGEU slot 6")
p.label("b_bgeu")
p.i_type("addi x13, x13, 1", 1, 13, 0, 13, "Landing 6: x13 = 6")

# Verify all 6 landings reached
p.i_type("addi x12, x0, 6", 6, 0, 0, 12, "x12 = 6 (expected landings)")
p.b_type("bne  x13, x12, fail", "fail", 13, 12, 1, "Verify all 6 forward landings reached")

# Backward loop
p.i_type("addi x3, x0, 2", 2, 0, 0, 3, "x3 = 2")
p.label("loop_top")
p.i_type("addi x3, x3, -1", -1, 3, 0, 3, "x3 = x3 - 1")
p.b_type("bne  x3, x0, loop_top", "loop_top", 3, 0, 1, "BNE backward branch to loop_top")

# ==============================================================================
# TEST 8: Upper & Jump: LUI, AUIPC, JAL, JALR (x14 = 8)
# ==============================================================================
p.i_type("addi x14, x0, 8", 8, 0, 0, 14, "Test 8: LUI, AUIPC, JAL, JALR")
p.label("auipc_site")
p.u_type("auipc x2, 0", 0, 2, opcode=0x17, comment="x2 = PC at auipc_site")
p.j_type("jal  x3, j_dest", "j_dest", 3, "JAL: return addr into x3, jump to j_dest")
p.label("j_dest")
# x3 is j_dest PC! Target is j_ok (j_dest + 8) with bit 0 set (+9). rd == rs1 == x3
p.jalr("jalr x3, 9(x3)", 9, 3, 0, 3, "JALR: target odd (bit 0 set), rd==rs1")
p.j_type("jal  x0, fail", "fail", 0, "Trap: skipped if JALR lands at j_ok")
p.label("j_ok")
p.r_type("sub  x4, x3, x2", 0x20, 2, 3, 0, 4, "x4 = jalr_ret - auipc_pc = 12")
p.i_type("addi x4, x4, -12", -12, 4, 0, 4, "x4 = x4 - 12 (must be 0)")
p.b_type("bne  x4, x0, fail", "fail", 4, 0, 1, "Verify AUIPC & JALR return address")

# ==============================================================================
# TEST 9: Memory Operations: SW, LW, SB (0..3), SH (0/2), LB/LBU, LH/LHU, neg offset (x14 = 9)
# ==============================================================================
test9_id = 9
p.i_type("addi x14, x0, 9", test9_id, 0, 0, 14, "Test 9: Comprehensive Memory Operations")
assert test9_id == 9

# SB at offsets 0, 1, 2, 3 to construct word 0x81F23412
p.i_type("addi x3, x0, 0x12", 0x12, 0, 0, 3, "x3 = 0x12 (byte 0)")
p.s_type("sb   x3, 0(x0)", 0, 3, 0, 0, "sb mem[0][7:0] = 0x12")
p.i_type("addi x4, x0, 0x34", 0x34, 0, 0, 4, "x4 = 0x34 (byte 1)")
p.s_type("sb   x4, 1(x0)", 1, 4, 0, 0, "sb mem[0][15:8] = 0x34")
p.i_type("addi x5, x0, -14", -14, 0, 0, 5, "x5 = 0xFFFFFFF2 (-14, byte 2=0xF2)")
p.s_type("sb   x5, 2(x0)", 2, 5, 0, 0, "sb mem[0][23:16] = 0xF2")
p.i_type("addi x6, x0, -127", -127, 0, 0, 6, "x6 = 0xFFFFFF81 (-127, byte 3=0x81)")
p.s_type("sb   x6, 3(x0)", 3, 6, 0, 0, "sb mem[0][31:24] = 0x81")

# Word 0 is now 0x81F23412. SW and store-then-load test:
p.load("lw   x1, 0(x0)", 0, 0, 2, 1, "lw x1 = mem[0] (0x81F23412)")
p.s_type("sw   x1, 4(x0)", 4, 1, 0, 2, "sw mem[1] = 0x81F23412")
p.load("lw   x2, 4(x0)", 4, 0, 2, 2, "Immediate LW from same address")
p.b_type("bne  x1, x2, fail", "fail", 1, 2, 1, "Verify SW store-then-immediate-load")

# LB & LBU sign 0 (byte 0: 0x12)
p.load("lb   x7, 0(x0)", 0, 0, 0, 7, "lb x7 = 0x12 (sign bit clear)")
p.load("lbu  x8, 0(x0)", 0, 0, 4, 8, "lbu x8 = 0x12 (sign bit clear)")
p.b_type("bne  x7, x8, fail", "fail", 7, 8, 1, "Verify LB == LBU when sign bit 0")

# LB & LBU sign 1 (byte 2: 0xF2)
p.load("lb   x9, 2(x0)", 2, 0, 0, 9, "lb x9 = 0xFFFFFFF2 (sign bit set)")
p.load("lbu  x11, 2(x0)", 2, 0, 4, 11, "lbu x11 = 0x000000F2 (sign bit set)")
p.b_type("bne  x9, x5, fail", "fail", 9, 5, 1, "Verify LB sign extension")
p.b_type("beq  x9, x11, fail", "fail", 9, 11, 0, "Verify LB != LBU when sign bit 1")

# SH at offset 0: store a visibly different value (0x0567) and verify read-back
p.i_type("addi x2, x0, 0x567", 0x567, 0, 0, 2, "x2 = 0x00000567 (new halfword 0)")
p.s_type("sh   x2, 0(x0)", 0, 2, 0, 1, "sh mem[0][15:0] = 0x0567")
p.load("lh   x12, 0(x0)", 0, 0, 1, 12, "lh x12 = 0x00000567 (sign bit 0)")
p.load("lhu  x13, 0(x0)", 0, 0, 5, 13, "lhu x13 = 0x00000567 (sign bit 0)")
p.b_type("bne  x12, x2, fail", "fail", 12, 2, 1, "Verify LH at offset 0 matches 0x0567")
p.b_type("bne  x13, x2, fail", "fail", 13, 2, 1, "Verify LHU at offset 0 matches 0x0567")

# SH at offset 2: store x5 (-14 = 0xFFFFFFF2, lower halfword = 0xFFF2, sign bit 1)
p.s_type("sh   x5, 2(x0)", 2, 5, 0, 1, "sh mem[0][31:16] = 0xFFF2 (kills M26)")

# Stage B1b fix: verify lower halfword is preserved as 0x0567 (kills M32)
p.load("lhu  x12, 0(x0)", 0, 0, 5, 12, "lhu x12 = mem[0][15:0] (must be 0x0567)")
p.b_type("bne  x12, x2, fail", "fail", 12, 2, 1, "Verify lower halfword preserved (kills M32)")

p.load("lh   x7, 2(x0)", 2, 0, 1, 7, "lh x7 = 0xFFFFFFF2 (sign ext)")
p.b_type("bne  x7, x5, fail", "fail", 7, 5, 1, "Verify LH equals x5 (0xFFFFFFF2)")
p.load("lhu  x8, 2(x0)", 2, 0, 5, 8, "lhu x8 = 0x0000FFF2 (zero ext)")
p.i_type("slli x11, x5, 16", 16, 5, 1, 11, "x11 = 0xFFF20000")
p.i_type("srli x11, x11, 16", 16, 11, 5, 11, "x11 = 0x0000FFF2")
p.b_type("bne  x8, x11, fail", "fail", 8, 11, 1, "Verify LHU equals 0x0000FFF2")
p.b_type("beq  x7, x8, fail", "fail", 7, 8, 0, "Verify LH != LHU when sign bit 1")

# Negative offset load: address 4 via negative offset (4 - test9_id = -5)
neg_offset = 4 - test9_id
assert neg_offset == -5
p.load(f"lw   x9, {neg_offset}(x14)", neg_offset, 14, 2, 9, f"lw mem[1] via negative offset {neg_offset}(x14), x14={test9_id}")
p.b_type("bne  x9, x1, fail", "fail", 9, 1, 1, "Verify negative offset load")

# ==============================================================================
# TEST 10: Non-vacuous x0 immutability test (x14 = 10)
# ==============================================================================
p.i_type("addi x14, x0, 10", 10, 0, 0, 14, "Test 10: x0 immutability")
p.i_type("addi x0, x0, 99", 99, 0, 0, 0, "Attempt write to x0 with ADDI")
p.load("lw   x0, 0(x0)", 0, 0, 2, 0, "Attempt write to x0 with LW")
p.j_type("jal  x0, j_x0_ok", "j_x0_ok", 0, "Attempt write to x0 with JAL")
p.label("j_x0_ok")
p.i_type("sltiu x1, x0, 1", 1, 0, 3, 1, "x1 = (x0 < 1) = 1 only if x0 reads 0")
p.i_type("addi x1, x1, -1", -1, 1, 0, 1, "x1 = x1 - 1 (must be 0)")
p.b_type("bne  x1, x0, fail", "fail", 1, 0, 1, "Verify x0 remains 0 (non-vacuous)")

# ==============================================================================
# PASS HANDLER
# ==============================================================================
p.label("pass")
p.u_type("lui  x10, 0x600D6", 0x600D6, 10, opcode=0x37, comment="PASS: x10 upper")
p.i_type("addi x10, x10, 0x00D", 0x00D, 10, 0, 10, "PASS: x10 = 0x600D600D")
p.label("pass_halt")
p.b_type("beq  x0, x0, pass_halt", "pass_halt", 0, 0, 0, "PASS Halt Loop")

# ==============================================================================
# FAIL HANDLER
# ==============================================================================
p.label("fail")
p.u_type("lui  x10, 0xBAD00", 0xBAD00, 10, opcode=0x37, comment="FAIL: x10 = 0xBAD00000")
p.r_type("or   x10, x10, x14", 0, 14, 10, 6, 10, "FAIL: x10 = 0xBAD00000 | test_id")
p.label("fail_halt")
p.b_type("beq  x0, x0, fail_halt", "fail_halt", 0, 0, 0, "FAIL Halt Loop")

total_words = len(p.instructions)
print(f"Total instructions: {total_words} words (Max: 256 words)")
print(f"PASS halt PC: 0x{p.labels['pass_halt']:02X} (Word {p.labels['pass_halt']//4})")
print(f"FAIL halt PC: 0x{p.labels['fail_halt']:02X} (Word {p.labels['fail_halt']//4})")
assert total_words <= 256, f"Program exceeds 256 words ({total_words})!"

# Format rom/bringup.hex
hex_lines = [
    "// =============================================================================",
    "// Program: rom/bringup.hex",
    "// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I",
    "// Project: RV32E Core (Task 003 Sensitive 256-word Bring-up ROM, Stage B1b)",
    "// Description: Comprehensive self-checking bring-up program covering all 10 ALU",
    "//              ops, all 6 branches forward/backward with distinct forward offsets,",
    "//              sub-word loads/stores (SB, SH, LB, LBU, LH, LHU), AUIPC/LUI/JAL/JALR,",
    "//              and robust x0 immutability.",
    f"// Total Words: {total_words} / 256",
    f"// PASS Halt PC: 0x{p.labels['pass_halt']:02X} with x10 = 0x600D600D",
    f"// FAIL Halt PC: 0x{p.labels['fail_halt']:02X} with x10 = 0xBAD00000 | test_id",
    "// ============================================================================="
]

rom_cases = []
for i, inst in enumerate(p.instructions):
    code = inst['emit_fn'](inst['pc'])
    hex_str = f"{code:08X}"
    line = f"{hex_str}  // 0x{inst['pc']:02X}: {inst['mnemonic']:<28} {inst['comment']}"
    hex_lines.append(line)
    rom_cases.append(f"            8'd{i}: instruction = 32'h{hex_str}; // 0x{inst['pc']:02X}: {inst['mnemonic']}")

with open('/home/saurabh-kumar123/tt-shared/rom/bringup.hex', 'w') as f:
    f.write("\n".join(hex_lines) + "\n")

print("Wrote /home/saurabh-kumar123/tt-shared/rom/bringup.hex")

# Generate synthesizable rtl/instruction_memory.v
cases_str = "\n".join(rom_cases)
imem_verilog = f"""// =============================================================================
// Module: instruction_memory
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 003 Stage B1b)
// Description: Synthesizable baked-in combinational ROM containing the hardware
//              bring-up program.
// Source: Generated directly from rom/bringup.hex ({total_words} words).
// NOTE ON DEPTH: The DEPTH parameter documents configuration capacity (256 words)
//                and does NOT dynamically resize the physical combinational ROM case.
// PASS Halt PC: 0x{p.labels['pass_halt']:02X} (x10 = 0x600D600D)
// FAIL Halt PC: 0x{p.labels['fail_halt']:02X} (x10 = 0xBAD00000 | test_id)
// Style: Pure combinational case statement with 8-bit index addr[9:2], default NOP.
// =============================================================================

`timescale 1ns / 1ps

module instruction_memory #(
    parameter DEPTH = 256
)(
    input  wire        clk,
    input  wire [31:0] addr,
    output reg  [31:0] instruction
);

    wire [7:0] word_idx = addr[9:2];

    always @(*) begin
        case (word_idx)
{cases_str}
            default: instruction = 32'h00000013; // NOP (addi x0, x0, 0)
        endcase
    end

endmodule
"""

with open('/home/saurabh-kumar123/tt-shared/rtl/instruction_memory.v', 'w') as f:
    f.write(imem_verilog)

print("Wrote /home/saurabh-kumar123/tt-shared/rtl/instruction_memory.v")

# Generate tb/rom_params.vh (Amendment Item 6)
rom_params_content = f"""// =============================================================================
// Header: tb/rom_params.vh
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 003 Stage B1b)
// Description: Auto-generated halt parameters for hardware bring-up ROM.
// Generated by: tb/assemble_bringup.py — DO NOT EDIT MANUALLY.
// =============================================================================

localparam PASS_HALT_PC = 32'h{p.labels['pass_halt']:08X};
localparam FAIL_HALT_PC = 32'h{p.labels['fail_halt']:08X};
localparam TOTAL_ROM_WORDS = {total_words};
"""

with open('/home/saurabh-kumar123/tt-shared/tb/rom_params.vh', 'w') as f:
    f.write(rom_params_content)

print("Wrote /home/saurabh-kumar123/tt-shared/tb/rom_params.vh")
