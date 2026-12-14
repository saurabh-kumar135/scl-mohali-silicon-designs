#!/usr/bin/env python3
"""Independent RV32E reference model and test-vector generator for A3 (riscv_tiny)."""
from pathlib import Path

MASK32 = 0xFFFFFFFF


def s32(x):
    x &= MASK32
    return x - 0x100000000 if (x & 0x80000000) else x


def sext(val, bits):
    sign = 1 << (bits - 1)
    val &= (1 << bits) - 1
    return (val - (1 << bits)) if (val & sign) else val


# RV32 instruction encoders (using x0..x4)
def enc_r(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 7) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_i(imm, rs1, funct3, rd, opcode=0x13):
    return ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 7) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_s(imm, rs2, rs1, funct3, opcode=0x23):
    imm &= 0xFFF
    return (((imm >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 7) << 12) | ((imm & 0x1F) << 7) | opcode


def enc_b(imm, rs2, rs1, funct3, opcode=0x63):
    imm &= 0x1FFF
    b12 = (imm >> 12) & 1
    b10_5 = (imm >> 5) & 0x3F
    b4_1 = (imm >> 1) & 0xF
    b11 = (imm >> 11) & 1
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 7) << 12) | (b4_1 << 8) | (b11 << 7) | opcode


def enc_u(imm20, rd, opcode):
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | opcode


def enc_j(imm, rd, opcode=0x6F):
    imm &= 0x1FFFFF
    b20 = (imm >> 20) & 1
    b10_1 = (imm >> 1) & 0x3FF
    b11 = (imm >> 11) & 1
    b19_12 = (imm >> 12) & 0xFF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | ((rd & 0x1F) << 7) | opcode


EBREAK = 0x00100073


def rv32_run(mem_in, max_steps=500):
    """Pure independent RV32I/E software reference simulator on 256-byte byte-addressed RAM."""
    mem = bytearray(mem_in)
    regs = [0] * 32
    pc = 0
    for _ in range(max_steps):
        insn = int.from_bytes(mem[pc:pc + 4], "little")
        op = insn & 0x7F
        rd = (insn >> 7) & 0x1F
        f3 = (insn >> 12) & 0x7
        rs1 = (insn >> 15) & 0x1F
        rs2 = (insn >> 20) & 0x1F
        f7 = (insn >> 25) & 0x7F
        next_pc = (pc + 4) & 0xFFF

        if insn == EBREAK:
            break
        elif op == 0x37:  # LUI
            val = insn & 0xFFFFF000
            if rd:
                regs[rd] = val
        elif op == 0x17:  # AUIPC
            val = (pc + (insn & 0xFFFFF000)) & MASK32
            if rd:
                regs[rd] = val
        elif op == 0x6F:  # JAL
            imm = sext(((insn >> 31) << 20) | (((insn >> 12) & 0xFF) << 12) | (((insn >> 20) & 1) << 11) | (((insn >> 21) & 0x3FF) << 1), 21)
            if rd:
                regs[rd] = (pc + 4) & MASK32
            next_pc = (pc + imm) & 0xFFF
        elif op == 0x67:  # JALR
            imm = sext(insn >> 20, 12)
            t = (regs[rs1] + imm) & ~1
            if rd:
                regs[rd] = (pc + 4) & MASK32
            next_pc = t & 0xFFF
        elif op == 0x63:  # BRANCH
            imm = sext(((insn >> 31) << 12) | (((insn >> 7) & 1) << 11) | (((insn >> 25) & 0x3F) << 5) | (((insn >> 8) & 0xF) << 1), 13)
            a, b = regs[rs1], regs[rs2]
            take = {
                0: a == b,
                1: a != b,
                4: s32(a) < s32(b),
                5: s32(a) >= s32(b),
                6: a < b,
                7: a >= b,
            }[f3]
            if take:
                next_pc = (pc + imm) & 0xFFF
        elif op == 0x03:  # LOAD
            addr = (regs[rs1] + sext(insn >> 20, 12)) & 0xFF
            if f3 == 0:  # LB
                val = sext(mem[addr], 8) & MASK32
            elif f3 == 1:  # LH
                val = sext(int.from_bytes(mem[addr:addr + 2], "little"), 16) & MASK32
            elif f3 == 2:  # LW
                val = int.from_bytes(mem[addr:addr + 4], "little")
            elif f3 == 4:  # LBU
                val = mem[addr]
            elif f3 == 5:  # LHU
                val = int.from_bytes(mem[addr:addr + 2], "little")
            else:
                raise ValueError(f3)
            if rd:
                regs[rd] = val
        elif op == 0x23:  # STORE
            imm = sext(((insn >> 25) << 5) | ((insn >> 7) & 0x1F), 12)
            addr = (regs[rs1] + imm) & 0xFF
            v = regs[rs2]
            if f3 == 0:  # SB
                mem[addr] = v & 0xFF
            elif f3 == 1:  # SH
                mem[addr:addr + 2] = (v & 0xFFFF).to_bytes(2, "little")
            elif f3 == 2:  # SW
                mem[addr:addr + 4] = (v & MASK32).to_bytes(4, "little")
            else:
                raise ValueError(f3)
        elif op == 0x13:  # OP-IMM
            imm = sext(insn >> 20, 12)
            a = regs[rs1]
            sh = (insn >> 20) & 0x1F
            if f3 == 0:
                val = (a + imm) & MASK32
            elif f3 == 1:
                val = (a << sh) & MASK32
            elif f3 == 2:
                val = 1 if s32(a) < imm else 0
            elif f3 == 3:
                val = 1 if a < (imm & MASK32) else 0
            elif f3 == 4:
                val = a ^ (imm & MASK32)
            elif f3 == 5:
                val = (s32(a) >> sh) & MASK32 if (f7 & 0x20) else (a >> sh)
            elif f3 == 6:
                val = a | (imm & MASK32)
            elif f3 == 7:
                val = a & (imm & MASK32)
            else:
                raise ValueError(f3)
            if rd:
                regs[rd] = val
        elif op == 0x33:  # OP
            a, b = regs[rs1], regs[rs2]
            sh = b & 0x1F
            if f3 == 0:
                val = (a - b) & MASK32 if (f7 & 0x20) else (a + b) & MASK32
            elif f3 == 1:
                val = (a << sh) & MASK32
            elif f3 == 2:
                val = 1 if s32(a) < s32(b) else 0
            elif f3 == 3:
                val = 1 if a < b else 0
            elif f3 == 4:
                val = a ^ b
            elif f3 == 5:
                val = (s32(a) >> sh) & MASK32 if (f7 & 0x20) else (a >> sh)
            elif f3 == 6:
                val = a | b
            elif f3 == 7:
                val = a & b
            else:
                raise ValueError(f3)
            if rd:
                regs[rd] = val
        else:
            raise ValueError(f"Unsupported opcode {op:#x}")
        regs[0] = 0
        pc = next_pc
    return regs, mem


def build_programs():
    progs = []

    # 1a. Comparisons: SLTI, SLTIU, SLT/SLTU equal + sign-boundary + -1 vs 1 -> 0x90..0xB4
    ins1a = [
        enc_u(0x80000, 1, 0x37),           # x1 = 0x80000000
        enc_u(0x80000, 2, 0x37),           # x2 = 0x80000000
        enc_i(-1, 2, 0, 2),                # x2 = 0x7FFFFFFF
        enc_r(0x00, 2, 1, 2, 3),           # slt  x3, x1, x2 (0x80000000 < 0x7FFFFFFF -> 1)
        enc_s(0x90, 3, 0, 2),
        enc_r(0x00, 2, 1, 3, 3),           # sltu x3, x1, x2 (0x80000000 < 0x7FFFFFFF unsigned -> 0)
        enc_s(0x94, 3, 0, 2),
        enc_r(0x00, 1, 1, 2, 3),           # slt  x3, x1, x1 (equal -> 0)
        enc_s(0x98, 3, 0, 2),
        enc_r(0x00, 1, 1, 3, 3),           # sltu x3, x1, x1 (equal -> 0)
        enc_s(0x9C, 3, 0, 2),
        enc_i(-1, 0, 0, 1),                # x1 = -1 (0xFFFFFFFF)
        enc_i(1, 0, 0, 2),                 # x2 = 1
        enc_r(0x00, 2, 1, 2, 3),           # slt  x3, -1, 1 -> 1
        enc_s(0xA0, 3, 0, 2),
        enc_r(0x00, 2, 1, 3, 3),           # sltu x3, -1, 1 -> 0
        enc_s(0xA4, 3, 0, 2),
        enc_i(1, 1, 2, 3),                 # slti  x3, x1(-1), 1 -> 1
        enc_s(0xA8, 3, 0, 2),
        enc_i(1, 1, 3, 3),                 # sltiu x3, x1(0xFFFFFFFF), 1 -> 0
        enc_s(0xAC, 3, 0, 2),
        enc_i(-1, 2, 2, 3),                # slti  x3, x2(1), -1 -> 0
        enc_s(0xB0, 3, 0, 2),
        enc_i(-1, 2, 3, 3),                # sltiu x3, x2(1), 0xFFFFFFFF -> 1
        enc_s(0xB4, 3, 0, 2),
        EBREAK,
    ]
    assert len(ins1a) * 4 <= 0x90, len(ins1a) * 4
    progs.append(("P1A_CMP", ins1a, {}, [
        ("SLT_SIGN_BOUND", 0x90), ("SLTU_SIGN_BOUND", 0x94),
        ("SLT_EQ", 0x98), ("SLTU_EQ", 0x9C),
        ("SLT_M1_1", 0xA0), ("SLTU_M1_1", 0xA4),
        ("SLTI_M1_1", 0xA8), ("SLTIU_M1_1", 0xAC),
        ("SLTI_1_M1", 0xB0), ("SLTIU_1_M1", 0xB4),
    ]))

    # 1b. R-type ADD, SUB, AND, OR, XOR on 0xA55A00F3 and 0x3C0F1235
    ins1b = [
        enc_u(0xA55A0, 1, 0x37),
        enc_i(0x0F3, 1, 0, 1),             # x1 = 0xA55A00F3
        enc_u(0x3C0F1, 2, 0x37),
        enc_i(0x235, 2, 0, 2),             # x2 = 0x3C0F1235
        enc_r(0x00, 2, 1, 0, 3), enc_s(0x90, 3, 0, 2),  # ADD
        enc_r(0x20, 2, 1, 0, 3), enc_s(0x94, 3, 0, 2),  # SUB
        enc_r(0x00, 2, 1, 7, 3), enc_s(0x98, 3, 0, 2),  # AND
        enc_r(0x00, 2, 1, 6, 3), enc_s(0x9C, 3, 0, 2),  # OR
        enc_r(0x00, 2, 1, 4, 3), enc_s(0xA0, 3, 0, 2),  # XOR
        EBREAK,
    ]
    assert len(ins1b) * 4 <= 0x90, len(ins1b) * 4
    progs.append(("P1B_RTYPE", ins1b, {}, [
        ("R_ADD", 0x90), ("R_SUB", 0x94), ("R_AND", 0x98), ("R_OR", 0x9C), ("R_XOR", 0xA0),
    ]))

    # 2a. Register shifts: SLL/SRL/SRA by 0, 1, 31 on 0x80000005
    ins2a = [
        enc_u(0x80000, 1, 0x37),
        enc_i(5, 1, 0, 1),                 # x1 = 0x80000005 (negative)
        enc_i(0, 0, 0, 2),                 # shamt = 0
        enc_r(0x00, 2, 1, 1, 3), enc_s(0x90, 3, 0, 2),  # SLL  by 0
        enc_r(0x00, 2, 1, 5, 3), enc_s(0x94, 3, 0, 2),  # SRL  by 0
        enc_r(0x20, 2, 1, 5, 3), enc_s(0x98, 3, 0, 2),  # SRA  by 0
        enc_i(1, 0, 0, 2),                 # shamt = 1
        enc_r(0x00, 2, 1, 1, 3), enc_s(0x9C, 3, 0, 2),  # SLL  by 1
        enc_r(0x00, 2, 1, 5, 3), enc_s(0xA0, 3, 0, 2),  # SRL  by 1
        enc_r(0x20, 2, 1, 5, 3), enc_s(0xA4, 3, 0, 2),  # SRA  by 1
        enc_i(31, 0, 0, 2),                # shamt = 31
        enc_r(0x00, 2, 1, 1, 3), enc_s(0xA8, 3, 0, 2),  # SLL  by 31
        enc_r(0x00, 2, 1, 5, 3), enc_s(0xAC, 3, 0, 2),  # SRL  by 31
        enc_r(0x20, 2, 1, 5, 3), enc_s(0xB0, 3, 0, 2),  # SRA  by 31
        EBREAK,
    ]
    assert len(ins2a) * 4 <= 0x90, len(ins2a) * 4
    progs.append(("P2A_SHIFTS_REG", ins2a, {}, [
        ("SLL_0", 0x90), ("SRL_0", 0x94), ("SRA_0", 0x98),
        ("SLL_1", 0x9C), ("SRL_1", 0xA0), ("SRA_1", 0xA4),
        ("SLL_31", 0xA8), ("SRL_31", 0xAC), ("SRA_31", 0xB0),
    ]))

    # 2b. Immediate shifts: SLLI/SRLI/SRAI by 0, 1, 31 on negative value 0x80000005
    ins2b = [
        enc_u(0x80000, 1, 0x37),
        enc_i(5, 1, 0, 1),                 # x1 = 0x80000005 (negative)
        enc_i(0, 1, 1, 3), enc_s(0x90, 3, 0, 2),               # SLLI 0
        enc_i(1, 1, 1, 3), enc_s(0x94, 3, 0, 2),               # SLLI 1
        enc_i(31, 1, 1, 3), enc_s(0x98, 3, 0, 2),              # SLLI 31
        enc_i(0, 1, 5, 3), enc_s(0x9C, 3, 0, 2),               # SRLI 0
        enc_i(1, 1, 5, 3), enc_s(0xA0, 3, 0, 2),               # SRLI 1
        enc_i(31, 1, 5, 3), enc_s(0xA4, 3, 0, 2),              # SRLI 31
        enc_i((0x20 << 5) | 0, 1, 5, 3), enc_s(0xA8, 3, 0, 2), # SRAI 0
        enc_i((0x20 << 5) | 1, 1, 5, 3), enc_s(0xAC, 3, 0, 2), # SRAI 1
        enc_i((0x20 << 5) | 31, 1, 5, 3), enc_s(0xB0, 3, 0, 2),# SRAI 31
        EBREAK,
    ]
    assert len(ins2b) * 4 <= 0x90, len(ins2b) * 4
    progs.append(("P2B_SHIFTS_IMM", ins2b, {}, [
        ("SLLI_NEG_0", 0x90), ("SLLI_NEG_1", 0x94), ("SLLI_NEG_31", 0x98),
        ("SRLI_NEG_0", 0x9C), ("SRLI_NEG_1", 0xA0), ("SRLI_NEG_31", 0xA4),
        ("SRAI_NEG_0", 0xA8), ("SRAI_NEG_1", 0xAC), ("SRAI_NEG_31", 0xB0),
    ]))

    # 3. All 6 branches: BEQ, BNE, BLT, BGE, BLTU, BGEU each TAKEN and NOT TAKEN
    # Accumulate bitmask in x4 (plus store 0/1 flags or final bitmask in 0xC0)
    ins3 = [
        enc_i(-1, 0, 0, 1),   # x1 = -1 (0xFFFFFFFF)
        enc_i(1, 0, 0, 2),    # x2 = 1
        enc_i(0, 0, 0, 4),    # x4 = 0 bitmask (12 bits for 12 branch checks)
        # BEQ taken (x1 == x1) -> skip fail ori, set bit 0
        enc_b(8, 1, 1, 0), enc_i(0x100, 4, 6, 4), enc_i(0x001, 4, 6, 4),
        # BEQ not taken (x1 == x2) -> must NOT skip addi 1<<1
        enc_b(8, 2, 1, 0), enc_i(0x002, 4, 6, 4),
        # BNE taken (x1 != x2) -> skip
        enc_b(8, 2, 1, 1), enc_i(0x100, 4, 6, 4), enc_i(0x004, 4, 6, 4),
        # BNE not taken (x1 != x1)
        enc_b(8, 1, 1, 1), enc_i(0x008, 4, 6, 4),
        # BLT taken (-1 < 1)
        enc_b(8, 2, 1, 4), enc_i(0x100, 4, 6, 4), enc_i(0x010, 4, 6, 4),
        # BLT not taken (1 < -1)
        enc_b(8, 1, 2, 4), enc_i(0x020, 4, 6, 4),
        # BGE taken (1 >= -1)
        enc_b(8, 1, 2, 5), enc_i(0x100, 4, 6, 4), enc_i(0x040, 4, 6, 4),
        # BGE not taken (-1 >= 1)
        enc_b(8, 2, 1, 5), enc_i(0x080, 4, 6, 4),
        enc_s(0xC0, 4, 0, 2), # save first 8 bits at 0xC0
        # BLTU taken (1 < 0xFFFFFFFF)
        enc_i(0, 0, 0, 4),
        enc_b(8, 1, 2, 6), enc_i(0x100, 4, 6, 4), enc_i(0x001, 4, 6, 4),
        # BLTU not taken (0xFFFFFFFF < 1)
        enc_b(8, 2, 1, 6), enc_i(0x002, 4, 6, 4),
        # BGEU taken (0xFFFFFFFF >= 1)
        enc_b(8, 2, 1, 7), enc_i(0x100, 4, 6, 4), enc_i(0x004, 4, 6, 4),
        # BGEU not taken (1 >= 0xFFFFFFFF)
        enc_b(8, 1, 2, 7), enc_i(0x008, 4, 6, 4),
        enc_s(0xC4, 4, 0, 2), # save 4 unsigned branch bits at 0xC4
        EBREAK,
    ]
    assert len(ins3) * 4 <= 0xC0, len(ins3) * 4
    progs.append(("P3_BRANCHES", ins3, {}, [
        ("BR_SIGNED_8", 0xC0), ("BR_UNSIGNED_4", 0xC4),
    ]))

    # 4. AUIPC, LUI, JAL, JALR (odd target & rd==rs1), writes to x0 ignored
    ins4 = [
        enc_i(123, 0, 0, 0),             # 0x00: addi x0, x0, 123 (ignored)
        enc_u(0x12345, 0, 0x37),         # 0x04: lui x0, 0x12345 (ignored)
        enc_u(0xABCDE, 1, 0x37),         # 0x08: lui x1, 0xABCDE -> sw 0x90
        enc_s(0x90, 1, 0, 2),            # 0x0C
        enc_u(0x00012, 1, 0x17),         # 0x10: auipc x1, 0x12 -> pc(0x10)+0x12000 = 0x12010
        enc_s(0x94, 1, 0, 2),            # 0x14
        enc_r(0x00, 1, 1, 0, 0),         # 0x18: add x0, x1, x1 (ignored)
        enc_s(0x98, 0, 0, 2),            # 0x1C: sw x0, 0x98(x0) -> must be 0
        enc_j(8, 1),                     # 0x20: jal x1, +8 -> 0x28, x1 = 0x24
        enc_i(0x555, 0, 0, 1),           # 0x24: skipped
        enc_s(0x9C, 1, 0, 2),            # 0x28: sw x1(0x24), 0x9C
        # JALR odd target + rd == rs1: x2 = 0x39 (odd -> jumps to 0x38), jalr x2, x2, 0 -> x2 = 0x34
        enc_i(0x39, 0, 0, 2),            # 0x2C: addi x2, x0, 0x39
        enc_i(0, 2, 0, 2, 0x67),         # 0x30: jalr x2, x2, 0 -> pc=0x38, x2=0x34
        enc_i(0x111, 0, 0, 2),           # 0x34: skipped
        enc_s(0xA0, 2, 0, 2),            # 0x38: sw x2(0x34), 0xA0
        EBREAK,                          # 0x3C
    ]
    progs.append(("P4_CTRL_X0", ins4, {}, [
        ("LUI_VAL", 0x90), ("AUIPC_VAL", 0x94), ("X0_IGNORED", 0x98),
        ("JAL_LINK", 0x9C), ("JALR_ODD_RDEQRS1_LINK", 0xA0),
    ]))

    # 5. Memory: SW, SB, LW, LBU (conforming) + SH, LB, LH, LHU (known RTL deviations vs RV32)
    init5 = {
        0x90: 0xDEADBEEF,  # word0
        0x94: 0x12345678,  # for SB/SW readback
        0x98: 0xAABBCCDD,  # target for SH (storing 0x11223344)
        0x9C: 0x123480F1,  # source for LB(0xF1->FFFFFFF1), LH(0x80F1->FFFF80F1), LHU(0x80F1->000080F1)
    }
    ins5 = [
        enc_i(0x90, 0, 2, 1, 0x03), enc_s(0xA0, 1, 0, 2),  # lw x1, 0x90(x0) -> 0xA0
        enc_i(0x90, 0, 4, 1, 0x03), enc_s(0xA4, 1, 0, 2),  # lbu x1, 0x90(x0) -> 0xEF -> 0xA4
        enc_i(0x5A, 0, 0, 1), enc_s(0x94, 1, 0, 0),        # sb x1(0x5A), 0x94(x0) -> upper 3 bytes 0x123456 preserved!
        enc_i(0x94, 0, 2, 2, 0x03), enc_s(0xA8, 2, 0, 2),  # lw x2, 0x94(x0) -> 0x1234565A -> 0xA8
        # Deviating 4 instructions:
        enc_u(0x11223, 3, 0x37), enc_i(0x344, 3, 0, 3),    # x3 = 0x11223344
        enc_s(0x98, 3, 0, 1),                              # SH x3, 0x98(x0) -> RV32 writes 2B (0xAABB3344); RTL writes 4B (0x11223344)
        enc_i(0x9C, 0, 0, 4, 0x03), enc_s(0xAC, 4, 0, 2),  # LB x4, 0x9C(x0) -> 0xAC
        enc_i(0x9C, 0, 1, 4, 0x03), enc_s(0xB0, 4, 0, 2),  # LH x4, 0x9C(x0) -> 0xB0
        enc_i(0x9C, 0, 5, 4, 0x03), enc_s(0xB4, 4, 0, 2),  # LHU x4, 0x9C(x0) -> 0xB4
        EBREAK,
    ]
    progs.append(("P5_MEM", ins5, init5, [
        ("MEM_LW", 0xA0), ("MEM_LBU", 0xA4), ("MEM_SB_LW", 0xA8),
        ("DEV_SH", 0x98), ("DEV_LB", 0xAC), ("DEV_LH", 0xB0), ("DEV_LHU", 0xB4),
    ]))
    return progs


def main():
    progs = build_programs()
    lines = []
    print("=== INDEPENDENT PYTHON RV32 REFERENCE MODEL (tb/ref_riscv_ext.py) ===")
    for pname, insns, init_words, checks in progs:
        mem = bytearray(256)
        for i, w in enumerate(insns):
            mem[4 * i:4 * i + 4] = w.to_bytes(4, "little")
        for a, w in init_words.items():
            mem[a:a + 4] = w.to_bytes(4, "little")
        regs, final_mem = rv32_run(mem)
        print(f"[{pname}] insns={len(insns)}")
        for cname, addr in checks:
            exp = int.from_bytes(final_mem[addr:addr + 4], "little")
            print(f"  {cname}: addr=0x{addr:02x} rv32_exp=0x{exp:08x}")
            lines.append((pname, cname, addr, exp))

    # Emit Verilog include helper with program loader tasks & expected constants
    out_vh = Path("/home/saurabh-kumar123/tt-shared/tb/ext_riscv_vectors.vh")
    with out_vh.open("w") as f:
        f.write("// Auto-generated by tb/ref_riscv_ext.py (independent Python RV32 model)\n")
        for idx, (pname, insns, init_words, checks) in enumerate(progs):
            f.write(f"task load_{pname};\nbegin\n")
            f.write("    for (i = 0; i < 256; i = i + 1) ext_ram[i] = 8'h00;\n")
            for i, w in enumerate(insns):
                f.write(f"    put_word(8'h{4*i:02x}, 32'h{w:08x});\n")
            for a, w in sorted(init_words.items()):
                f.write(f"    put_word(8'h{a:02x}, 32'h{w:08x});\n")
            f.write("end\nendtask\n")
            f.write(f"task check_{pname};\nbegin\n")
            # Build temporary memory snapshot to print exact RV32 expectations
            mem = bytearray(256)
            for i, w in enumerate(insns):
                mem[4 * i:4 * i + 4] = w.to_bytes(4, "little")
            for a, w in init_words.items():
                mem[a:a + 4] = w.to_bytes(4, "little")
            _, final_mem = rv32_run(mem)
            for cname, addr in checks:
                exp = int.from_bytes(final_mem[addr:addr + 4], "little")
                is_dev = 1 if cname.startswith("DEV_") else 0
                f.write(f'    check_word("{cname}", 8\'h{addr:02x}, 32\'h{exp:08x}, {is_dev});\n')
            f.write("end\nendtask\n")
    print(f"Wrote {out_vh}")


if __name__ == "__main__":
    main()
