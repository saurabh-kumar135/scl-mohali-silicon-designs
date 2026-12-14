// =============================================================================
// Module: instruction_memory
// Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
// Project: RV32E Core (Task 003 Stage B1b)
// Description: Synthesizable baked-in combinational ROM containing the hardware
//              bring-up program.
// Source: Generated directly from rom/bringup.hex (162 words).
// NOTE ON DEPTH: The DEPTH parameter documents configuration capacity (256 words)
//                and does NOT dynamically resize the physical combinational ROM case.
// PASS Halt PC: 0x278 (x10 = 0x600D600D)
// FAIL Halt PC: 0x284 (x10 = 0xBAD00000 | test_id)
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
            8'd0: instruction = 32'h00100713; // 0x00: addi x14, x0, 1
            8'd1: instruction = 32'h00F00093; // 0x04: addi x1, x0, 15
            8'd2: instruction = 32'h01900113; // 0x08: addi x2, x0, 25
            8'd3: instruction = 32'h002081B3; // 0x0C: add  x3, x1, x2
            8'd4: instruction = 32'h40118233; // 0x10: sub  x4, x3, x1
            8'd5: instruction = 32'h26221463; // 0x14: bne  x4, x2, fail
            8'd6: instruction = 32'h0020F2B3; // 0x18: and  x5, x1, x2
            8'd7: instruction = 32'h0020E333; // 0x1C: or   x6, x1, x2
            8'd8: instruction = 32'h0020C3B3; // 0x20: xor  x7, x1, x2
            8'd9: instruction = 32'h00728433; // 0x24: add  x8, x5, x7
            8'd10: instruction = 32'h24641A63; // 0x28: bne  x8, x6, fail
            8'd11: instruction = 32'h00200713; // 0x2C: addi x14, x0, 2
            8'd12: instruction = 32'hFF000093; // 0x30: addi x1, x0, -16
            8'd13: instruction = 32'h00200113; // 0x34: addi x2, x0, 2
            8'd14: instruction = 32'h0020D1B3; // 0x38: srl  x3, x1, x2
            8'd15: instruction = 32'h0001A233; // 0x3C: slt  x4, x3, x0
            8'd16: instruction = 32'h22021E63; // 0x40: bne  x4, x0, fail
            8'd17: instruction = 32'hFFC00793; // 0x44: addi x15, x0, -4
            8'd18: instruction = 32'h4020D2B3; // 0x48: sra  x5, x1, x2
            8'd19: instruction = 32'h22F29863; // 0x4C: bne  x5, x15, fail
            8'd20: instruction = 32'h00229333; // 0x50: sll  x6, x5, x2
            8'd21: instruction = 32'h22131463; // 0x54: bne  x6, x1, fail
            8'd22: instruction = 32'h00300713; // 0x58: addi x14, x0, 3
            8'd23: instruction = 32'hFFF00093; // 0x5C: addi x1, x0, -1
            8'd24: instruction = 32'h00100113; // 0x60: addi x2, x0, 1
            8'd25: instruction = 32'h0020A1B3; // 0x64: slt  x3, x1, x2
            8'd26: instruction = 32'h0020B233; // 0x68: sltu x4, x1, x2
            8'd27: instruction = 32'h20219863; // 0x6C: bne  x3, x2, fail
            8'd28: instruction = 32'h20021663; // 0x70: bne  x4, x0, fail
            8'd29: instruction = 32'h00400713; // 0x74: addi x14, x0, 4
            8'd30: instruction = 32'h02A00093; // 0x78: addi x1, x0, 42
            8'd31: instruction = 32'h00F0F113; // 0x7C: andi x2, x1, 15
            8'd32: instruction = 32'h00516193; // 0x80: ori  x3, x2, 5
            8'd33: instruction = 32'h0091C213; // 0x84: xori x4, x3, 9
            8'd34: instruction = 32'hFFA20213; // 0x88: addi x4, x4, -6
            8'd35: instruction = 32'h1E021863; // 0x8C: bne  x4, x0, fail
            8'd36: instruction = 32'h00500713; // 0x90: addi x14, x0, 5
            8'd37: instruction = 32'hFF000093; // 0x94: addi x1, x0, -16
            8'd38: instruction = 32'h0020D113; // 0x98: srli x2, x1, 2
            8'd39: instruction = 32'h000121B3; // 0x9C: slt  x3, x2, x0
            8'd40: instruction = 32'h1C019E63; // 0xA0: bne  x3, x0, fail
            8'd41: instruction = 32'h4020D213; // 0xA4: srai x4, x1, 2
            8'd42: instruction = 32'h1CF21A63; // 0xA8: bne  x4, x15, fail
            8'd43: instruction = 32'h00221293; // 0xAC: slli x5, x4, 2
            8'd44: instruction = 32'h1C129663; // 0xB0: bne  x5, x1, fail
            8'd45: instruction = 32'h00600713; // 0xB4: addi x14, x0, 6
            8'd46: instruction = 32'hFF600093; // 0xB8: addi x1, x0, -10
            8'd47: instruction = 32'hFFB0A113; // 0xBC: slti x2, x1, -5
            8'd48: instruction = 32'hFFB0B193; // 0xC0: sltiu x3, x1, -5
            8'd49: instruction = 32'h1A311C63; // 0xC4: bne  x2, x3, fail
            8'd50: instruction = 32'h00A00213; // 0xC8: addi x4, x0, 10
            8'd51: instruction = 32'hFFB22293; // 0xCC: slti x5, x4, -5
            8'd52: instruction = 32'h1A029663; // 0xD0: bne  x5, x0, fail
            8'd53: instruction = 32'hFFB23313; // 0xD4: sltiu x6, x4, -5
            8'd54: instruction = 32'h1A231263; // 0xD8: bne  x6, x2, fail
            8'd55: instruction = 32'h00700713; // 0xDC: addi x14, x0, 7
            8'd56: instruction = 32'hFF600093; // 0xE0: addi x1, x0, -10
            8'd57: instruction = 32'h00A00113; // 0xE4: addi x2, x0, 10
            8'd58: instruction = 32'h00000693; // 0xE8: addi x13, x0, 0
            8'd59: instruction = 32'h18208863; // 0xEC: beq  x1, x2, fail
            8'd60: instruction = 32'h18109663; // 0xF0: bne  x1, x1, fail
            8'd61: instruction = 32'h1820D463; // 0xF4: bge  x1, x2, fail
            8'd62: instruction = 32'h18114263; // 0xF8: blt  x2, x1, fail
            8'd63: instruction = 32'h1820E063; // 0xFC: bltu x1, x2, fail
            8'd64: instruction = 32'h16117E63; // 0x100: bgeu x2, x1, fail
            8'd65: instruction = 32'h00209463; // 0x104: bne  x1, x2, b_bne
            8'd66: instruction = 32'h1740006F; // 0x108: jal  x0, fail
            8'd67: instruction = 32'h00168693; // 0x10C: addi x13, x13, 1
            8'd68: instruction = 32'h00108663; // 0x110: beq  x1, x1, b_beq
            8'd69: instruction = 32'h1680006F; // 0x114: jal  x0, fail
            8'd70: instruction = 32'h1640006F; // 0x118: jal  x0, fail
            8'd71: instruction = 32'h00168693; // 0x11C: addi x13, x13, 1
            8'd72: instruction = 32'h0020C863; // 0x120: blt  x1, x2, b_blt
            8'd73: instruction = 32'h1580006F; // 0x124: jal  x0, fail
            8'd74: instruction = 32'h1540006F; // 0x128: jal  x0, fail
            8'd75: instruction = 32'h1500006F; // 0x12C: jal  x0, fail
            8'd76: instruction = 32'h00168693; // 0x130: addi x13, x13, 1
            8'd77: instruction = 32'h00115A63; // 0x134: bge  x2, x1, b_bge
            8'd78: instruction = 32'h1440006F; // 0x138: jal  x0, fail
            8'd79: instruction = 32'h1400006F; // 0x13C: jal  x0, fail
            8'd80: instruction = 32'h13C0006F; // 0x140: jal  x0, fail
            8'd81: instruction = 32'h1380006F; // 0x144: jal  x0, fail
            8'd82: instruction = 32'h00168693; // 0x148: addi x13, x13, 1
            8'd83: instruction = 32'h00116C63; // 0x14C: bltu x2, x1, b_bltu
            8'd84: instruction = 32'h12C0006F; // 0x150: jal  x0, fail
            8'd85: instruction = 32'h1280006F; // 0x154: jal  x0, fail
            8'd86: instruction = 32'h1240006F; // 0x158: jal  x0, fail
            8'd87: instruction = 32'h1200006F; // 0x15C: jal  x0, fail
            8'd88: instruction = 32'h11C0006F; // 0x160: jal  x0, fail
            8'd89: instruction = 32'h00168693; // 0x164: addi x13, x13, 1
            8'd90: instruction = 32'h0020FE63; // 0x168: bgeu x1, x2, b_bgeu
            8'd91: instruction = 32'h1100006F; // 0x16C: jal  x0, fail
            8'd92: instruction = 32'h10C0006F; // 0x170: jal  x0, fail
            8'd93: instruction = 32'h1080006F; // 0x174: jal  x0, fail
            8'd94: instruction = 32'h1040006F; // 0x178: jal  x0, fail
            8'd95: instruction = 32'h1000006F; // 0x17C: jal  x0, fail
            8'd96: instruction = 32'h0FC0006F; // 0x180: jal  x0, fail
            8'd97: instruction = 32'h00168693; // 0x184: addi x13, x13, 1
            8'd98: instruction = 32'h00600613; // 0x188: addi x12, x0, 6
            8'd99: instruction = 32'h0EC69863; // 0x18C: bne  x13, x12, fail
            8'd100: instruction = 32'h00200193; // 0x190: addi x3, x0, 2
            8'd101: instruction = 32'hFFF18193; // 0x194: addi x3, x3, -1
            8'd102: instruction = 32'hFE019EE3; // 0x198: bne  x3, x0, loop_top
            8'd103: instruction = 32'h00800713; // 0x19C: addi x14, x0, 8
            8'd104: instruction = 32'h00000117; // 0x1A0: auipc x2, 0
            8'd105: instruction = 32'h004001EF; // 0x1A4: jal  x3, j_dest
            8'd106: instruction = 32'h009181E7; // 0x1A8: jalr x3, 9(x3)
            8'd107: instruction = 32'h0D00006F; // 0x1AC: jal  x0, fail
            8'd108: instruction = 32'h40218233; // 0x1B0: sub  x4, x3, x2
            8'd109: instruction = 32'hFF420213; // 0x1B4: addi x4, x4, -12
            8'd110: instruction = 32'h0C021263; // 0x1B8: bne  x4, x0, fail
            8'd111: instruction = 32'h00900713; // 0x1BC: addi x14, x0, 9
            8'd112: instruction = 32'h01200193; // 0x1C0: addi x3, x0, 0x12
            8'd113: instruction = 32'h00300023; // 0x1C4: sb   x3, 0(x0)
            8'd114: instruction = 32'h03400213; // 0x1C8: addi x4, x0, 0x34
            8'd115: instruction = 32'h004000A3; // 0x1CC: sb   x4, 1(x0)
            8'd116: instruction = 32'hFF200293; // 0x1D0: addi x5, x0, -14
            8'd117: instruction = 32'h00500123; // 0x1D4: sb   x5, 2(x0)
            8'd118: instruction = 32'hF8100313; // 0x1D8: addi x6, x0, -127
            8'd119: instruction = 32'h006001A3; // 0x1DC: sb   x6, 3(x0)
            8'd120: instruction = 32'h00002083; // 0x1E0: lw   x1, 0(x0)
            8'd121: instruction = 32'h00102223; // 0x1E4: sw   x1, 4(x0)
            8'd122: instruction = 32'h00402103; // 0x1E8: lw   x2, 4(x0)
            8'd123: instruction = 32'h08209863; // 0x1EC: bne  x1, x2, fail
            8'd124: instruction = 32'h00000383; // 0x1F0: lb   x7, 0(x0)
            8'd125: instruction = 32'h00004403; // 0x1F4: lbu  x8, 0(x0)
            8'd126: instruction = 32'h08839263; // 0x1F8: bne  x7, x8, fail
            8'd127: instruction = 32'h00200483; // 0x1FC: lb   x9, 2(x0)
            8'd128: instruction = 32'h00204583; // 0x200: lbu  x11, 2(x0)
            8'd129: instruction = 32'h06549C63; // 0x204: bne  x9, x5, fail
            8'd130: instruction = 32'h06B48A63; // 0x208: beq  x9, x11, fail
            8'd131: instruction = 32'h56700113; // 0x20C: addi x2, x0, 0x567
            8'd132: instruction = 32'h00201023; // 0x210: sh   x2, 0(x0)
            8'd133: instruction = 32'h00001603; // 0x214: lh   x12, 0(x0)
            8'd134: instruction = 32'h00005683; // 0x218: lhu  x13, 0(x0)
            8'd135: instruction = 32'h06261063; // 0x21C: bne  x12, x2, fail
            8'd136: instruction = 32'h04269E63; // 0x220: bne  x13, x2, fail
            8'd137: instruction = 32'h00501123; // 0x224: sh   x5, 2(x0)
            8'd138: instruction = 32'h00005603; // 0x228: lhu  x12, 0(x0)
            8'd139: instruction = 32'h04261863; // 0x22C: bne  x12, x2, fail
            8'd140: instruction = 32'h00201383; // 0x230: lh   x7, 2(x0)
            8'd141: instruction = 32'h04539463; // 0x234: bne  x7, x5, fail
            8'd142: instruction = 32'h00205403; // 0x238: lhu  x8, 2(x0)
            8'd143: instruction = 32'h01029593; // 0x23C: slli x11, x5, 16
            8'd144: instruction = 32'h0105D593; // 0x240: srli x11, x11, 16
            8'd145: instruction = 32'h02B41C63; // 0x244: bne  x8, x11, fail
            8'd146: instruction = 32'h02838A63; // 0x248: beq  x7, x8, fail
            8'd147: instruction = 32'hFFB72483; // 0x24C: lw   x9, -5(x14)
            8'd148: instruction = 32'h02149663; // 0x250: bne  x9, x1, fail
            8'd149: instruction = 32'h00A00713; // 0x254: addi x14, x0, 10
            8'd150: instruction = 32'h06300013; // 0x258: addi x0, x0, 99
            8'd151: instruction = 32'h00002003; // 0x25C: lw   x0, 0(x0)
            8'd152: instruction = 32'h0040006F; // 0x260: jal  x0, j_x0_ok
            8'd153: instruction = 32'h00103093; // 0x264: sltiu x1, x0, 1
            8'd154: instruction = 32'hFFF08093; // 0x268: addi x1, x1, -1
            8'd155: instruction = 32'h00009863; // 0x26C: bne  x1, x0, fail
            8'd156: instruction = 32'h600D6537; // 0x270: lui  x10, 0x600D6
            8'd157: instruction = 32'h00D50513; // 0x274: addi x10, x10, 0x00D
            8'd158: instruction = 32'h00000063; // 0x278: beq  x0, x0, pass_halt
            8'd159: instruction = 32'hBAD00537; // 0x27C: lui  x10, 0xBAD00
            8'd160: instruction = 32'h00E56533; // 0x280: or   x10, x10, x14
            8'd161: instruction = 32'h00000063; // 0x284: beq  x0, x0, fail_halt
            default: instruction = 32'h00000013; // NOP (addi x0, x0, 0)
        endcase
    end

endmodule
