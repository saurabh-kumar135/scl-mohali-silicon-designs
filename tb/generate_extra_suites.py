import sys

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
    imm19_12 = (imm >> 12) & 0xFF
    imm11 = (imm >> 11) & 1
    imm10_1 = (imm >> 1) & 0x3FF
    return (imm20 << 31) | (imm10_1 << 21) | (imm11 << 20) | (imm19_12 << 12) | (rd << 7) | opcode

class Assembler:
    def __init__(self):
        self.instructions = []
        self.labels = {}

    def label(self, name):
        self.labels[name] = len(self.instructions) * 4

    def add(self, mnemonic, emit_fn, comment=""):
        pc = len(self.instructions) * 4
        self.instructions.append({'pc': pc, 'mnemonic': mnemonic, 'emit_fn': emit_fn, 'comment': comment})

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

    def write_hex(self, filename, title):
        lines = [
            "// =============================================================================",
            f"// Program: {filename}",
            f"// Title: {title}",
            f"// Total Words: {len(self.instructions)}",
            "// ============================================================================="
        ]
        for inst in self.instructions:
            code = inst['emit_fn'](inst['pc'])
            lines.append(f"{code:08X} // 0x{inst['pc']:02X}: {inst['mnemonic']:<24} {inst['comment']}")
        with open(filename, 'w') as f:
            f.write("\n".join(lines) + "\n")
        print(f"Wrote {filename} ({len(self.instructions)} words)")

# ==============================================================================
# SUITE 6: prog_branch_all.hex
# ==============================================================================
a6 = Assembler()
a6.i_type("addi x1, x0, -10", -10, 0, 0, 1, "x1 = -10")
a6.i_type("addi x2, x0, 10", 10, 0, 0, 2, "x2 = 10")
a6.i_type("addi x3, x0, 10", 10, 0, 0, 3, "x3 = 10")
a6.i_type("addi x4, x0, -10", -10, 0, 0, 4, "x4 = -10")

# 1. BEQ
a6.b_type("beq  x2, x3, f_beq", "f_beq", 2, 3, 0, "BEQ 10==10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_beq")
a6.b_type("beq  x1, x2, trap", "trap", 1, 2, 0, "BEQ -10==10 not taken")

# 2. BNE
a6.b_type("bne  x1, x2, f_bne", "f_bne", 1, 2, 1, "BNE -10!=10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_bne")
a6.b_type("bne  x2, x3, trap", "trap", 2, 3, 1, "BNE 10!=10 not taken")

# 3. BLT
a6.b_type("blt  x1, x2, f_blt", "f_blt", 1, 2, 4, "BLT -10<10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_blt")
a6.b_type("blt  x2, x1, trap", "trap", 2, 1, 4, "BLT 10<-10 not taken")

# 4. BGE
a6.b_type("bge  x2, x1, f_bge", "f_bge", 2, 1, 5, "BGE 10>=-10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_bge")
a6.b_type("bge  x1, x2, trap", "trap", 1, 2, 5, "BGE -10>=10 not taken")

# 5. BLTU
a6.b_type("bltu x2, x1, f_bltu", "f_bltu", 2, 1, 6, "BLTU 10 < unsigned -10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_bltu")
a6.b_type("bltu x1, x2, trap", "trap", 1, 2, 6, "BLTU unsigned -10 < 10 not taken")

# 6. BGEU
a6.b_type("bgeu x1, x2, f_bgeu", "f_bgeu", 1, 2, 7, "BGEU unsigned -10 >= 10 taken")
a6.j_type("jal  x0, trap", "trap", 0, "Trap")
a6.label("f_bgeu")
a6.b_type("bgeu x2, x1, trap", "trap", 2, 1, 7, "BGEU 10 >= unsigned -10 not taken")

# 7. Backward branch loop (runs 3x)
a6.i_type("addi x5, x0, 3", 3, 0, 0, 5, "x5 = 3 (loop counter)")
a6.i_type("addi x6, x0, 0", 0, 0, 0, 6, "x6 = 0")
a6.label("loop_back")
a6.i_type("addi x6, x6, 5", 5, 6, 0, 6, "x6 += 5")
a6.i_type("addi x5, x5, -1", -1, 5, 0, 5, "x5 -= 1")
a6.b_type("bne  x5, x0, loop_back", "loop_back", 5, 0, 1, "Backward branch while x5!=0")
a6.b_type("bne  x5, x0, trap", "trap", 5, 0, 1, "Backward branch not taken")

a6.i_type("addi x10, x0, 60", 60, 0, 0, 10, "Success: x10 = 60")
a6.label("halt")
a6.b_type("beq  x0, x0, halt", "halt", 0, 0, 0, "Halt loop")
a6.label("trap")
a6.i_type("addi x10, x0, -1", -1, 0, 0, 10, "Trap: x10 = -1")
a6.label("trap_halt")
a6.b_type("beq  x0, x0, trap_halt", "trap_halt", 0, 0, 0, "Trap halt loop")

a6.write_hex("/home/saurabh-kumar123/tt-shared/tb/prog_branch_all.hex", "Suite 6: In-Core All Branches (Fwd & Back)")
print(f"Suite 6 Halt PC: 0x{a6.labels['halt']:02X}")

# ==============================================================================
# SUITE 7: prog_mem_ext.hex
# ==============================================================================
a7 = Assembler()
a7.i_type("addi x1, x0, 16", 16, 0, 0, 1, "x1 = 16 (base address 0x10)")
a7.u_type("lui  x2, 0x12345", 0x12345, 2, opcode=0x37, comment="x2 = 0x12345000")
a7.i_type("ori  x2, x2, 0x678", 0x678, 2, 6, 2, "x2 = 0x12345678")
a7.s_type("sw   x2, -4(x1)", -4, 2, 1, 2, "mem[12] = 0x12345678 (negative offset -4)")
a7.load  ("lw   x3, -4(x1)", -4, 1, 2, 3, "x3 = mem[12] (store-then-load immediate)")
a7.r_type("add  x4, x3, x3", 0, 3, 3, 0, 4, "x4 = x3 + x3 = 0x2468ACF0 (load-use)")

# Sub-word non-zero offsets
a7.i_type("addi x5, x0, -16", -16, 0, 0, 5, "x5 = 0xFFFFFFF0 (-16)")
a7.s_type("sb   x5, 1(x1)", 1, 5, 1, 0, "mem[17] = 0xF0 (byte 1 of word 16)")
a7.load  ("lb   x6, 1(x1)", 1, 1, 0, 6, "x6 = 0xFFFFFFF0 (-16 sign extended)")
a7.load  ("lbu  x7, 1(x1)", 1, 1, 4, 7, "x7 = 0x000000F0 (240 zero extended)")

a7.i_type("addi x8, x0, -256", -256, 0, 0, 8, "x8 = 0xFFFFFF00")
a7.s_type("sh   x8, 2(x1)", 2, 8, 1, 1, "mem[18] = 0xFF00 (halfword 1 of word 16)")
a7.load  ("lh   x9, 2(x1)", 2, 1, 1, 9, "x9 = 0xFFFFFF00 (-256 sign extended)")
a7.load  ("lhu  x11, 2(x1)", 2, 1, 5, 11, "x11 = 0x0000FF00 (65280 zero extended)")

a7.i_type("addi x10, x0, 77", 77, 0, 0, 10, "Success: x10 = 77")
a7.label("halt")
a7.b_type("beq  x0, x0, halt", "halt", 0, 0, 0, "Halt loop")

a7.write_hex("/home/saurabh-kumar123/tt-shared/tb/prog_mem_ext.hex", "Suite 7: Memory Non-Zero/Negative Offsets & Sub-words")
print(f"Suite 7 Halt PC: 0x{a7.labels['halt']:02X}")

# ==============================================================================
# SUITE 8: prog_x0.hex
# ==============================================================================
a8 = Assembler()
a8.i_type("addi x1, x0, 10", 10, 0, 0, 1, "x1 = 10")
a8.i_type("addi x0, x0, 5", 5, 0, 0, 0, "addi x0, x0, 5 (ignored)")
a8.s_type("sw   x1, 0(x0)", 0, 1, 0, 2, "sw x1, 0(x0)")
a8.load  ("lw   x0, 0(x0)", 0, 0, 2, 0, "lw x0, 0(x0) (ignored)")
a8.j_type("jal  x0, skip_jal", "skip_jal", 0, "jal x0 (jump without link)")
a8.i_type("addi x1, x1, 99", 99, 1, 0, 1, "Trap: should be skipped")
a8.label("skip_jal")
a8.i_type("addi x2, x0, 36", 36, 0, 0, 2, "x2 = 36 (target PC)")
a8.jalr  ("jalr x0, 0(x2)", 0, 2, 0, 0, "jalr x0, 0(x2) (jump without link)")
a8.i_type("addi x1, x1, 99", 99, 1, 0, 1, "Trap: should be skipped by jalr")
a8.label("target_pc") # at 0x24 = 36
a8.i_type("addi x10, x1, 20", 20, 1, 0, 10, "x10 = 10 + 20 = 30")
a8.label("halt")
a8.b_type("beq  x0, x0, halt", "halt", 0, 0, 0, "Halt loop")

a8.write_hex("/home/saurabh-kumar123/tt-shared/tb/prog_x0.hex", "Suite 8: x0 Immutability & Link Discard")
print(f"Suite 8 Halt PC: 0x{a8.labels['halt']:02X}")
