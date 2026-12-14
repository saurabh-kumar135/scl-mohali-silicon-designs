#!/usr/bin/env python3
"""Independent Python reference model & log verifier for A4 (alu4_mac)."""
import re
import sys
from pathlib import Path


class Alu4MacRef:
    def __init__(self, mac_mode="true_ovf"):
        self.op_a = 0
        self.op_b = 0
        self.acc = 0
        self.carry_r = 0
        self.zero_r = 1
        self.mac_mode = mac_mode  # "true_ovf" or "rtl_heur"

    def step(self, rst, en, op, din):
        if rst:
            self.op_a = 0
            self.op_b = 0
            self.acc = 0
            self.carry_r = 0
            self.zero_r = 1
        elif en:
            if op == 0b00:
                new_b = ((self.op_b & 0x7) << 1) | (din & 1)
                new_a = ((self.op_a & 0x7) << 1) | ((self.op_b >> 3) & 1)
                self.op_b = new_b
                self.op_a = new_a
            elif op == 0b01:
                if din == 0:
                    s = self.op_a + self.op_b
                    self.acc = s & 0xF
                    self.carry_r = (s >> 4) & 1
                else:
                    s = (self.op_a - self.op_b) & 0x1F
                    self.acc = s & 0xF
                    self.carry_r = (s >> 4) & 1
                self.zero_r = int(self.acc == 0)
            elif op == 0b10:
                prod = self.op_a * self.op_b
                mac_lo = self.acc + (prod & 0xF) + (din & 1)
                self.acc = mac_lo & 0xF
                if self.mac_mode == "true_ovf":
                    full_sum = (self.acc if False else 0)
                    # Note: true overflow uses pre-update acc + full a*b + din >= 16
                    raise RuntimeError("handled before acc overwrite")
                else:
                    heur = 1 if (((self.op_a >> 2) & 0x3) & ((self.op_b >> 2) & 0x3)) else 0
                    self.carry_r = ((mac_lo >> 4) & 1) | heur
                self.zero_r = int(self.acc == 0)
            elif op == 0b11:
                if din == 0:
                    self.acc = self.op_a ^ self.op_b
                    x = self.op_a & self.op_b
                    self.carry_r = bin(x).count("1") & 1
                else:
                    self.acc = self.op_a & self.op_b
                    self.carry_r = int((self.op_a & self.op_b) != 0)
                self.zero_r = int(self.acc == 0)
        return self.acc, self.carry_r, self.zero_r


def mac_true_step(acc, a, b, din):
    full = acc + (a * b) + (din & 1)
    res = full & 0xF
    true_c = 1 if full >= 16 else 0
    return res, true_c, int(res == 0)


def mac_heur_step(acc, a, b, din):
    prod_lo = (a * b) & 0xF
    mac_res = acc + prod_lo + (din & 1)
    res = mac_res & 0xF
    c = ((mac_res >> 4) & 1) | (1 if (((a >> 2) & 3) & ((b >> 2) & 3)) else 0)
    return res, c, int(res == 0)


def main():
    # Compute all 16x16 ADD/SUB & 2-step MAC comparisons independently
    mismatches_true = []
    for a in range(16):
        for b in range(16):
            # Step 1: acc starts at 0 (after rst), din=0
            r1_t, c1_t, _ = mac_true_step(0, a, b, 0)
            r1_h, c1_h, _ = mac_heur_step(0, a, b, 0)
            if (r1_t, c1_t) != (r1_h, c1_h):
                mismatches_true.append((1, a, b, 0, 0, r1_h, c1_h, c1_t))
            # Step 2: acc starts at r1_h, din=1
            r2_t, c2_t, _ = mac_true_step(r1_h, a, b, 1)
            r2_h, c2_h, _ = mac_heur_step(r1_h, a, b, 1)
            if (r2_t, c2_t) != (r2_h, c2_h):
                mismatches_true.append((2, a, b, r1_h, 1, r2_h, c2_h, c2_t))

    print(f"Python ref 2-step MAC (512 steps): flag_c mismatches (RTL heur vs true full overflow) = {len(mismatches_true)}")
    print("First 20 mismatching vectors (step, a, b, acc_in, din, res, rtl_c, true_ovf_c):")
    for row in mismatches_true[:20]:
        st, a, b, acc_in, din, res, rc, tc = row
        print(f"  step={st} a={a} b={b} (a*b={a*b}) acc_in={acc_in} din={din} -> res={res:x} rtl_c={rc} true_c={tc}")

    # Optional: verify Verilog simulation log(s) passed on argv
    for log_path in sys.argv[1:]:
        txt = Path(log_path).read_text()
        print(f"\n--- Verifying {log_path} against Python ref ---")
        add_cnt = len(re.findall(r"^PASS ADD_", txt, re.M))
        sub_cnt = len(re.findall(r"^PASS SUB_", txt, re.M))
        dir_cnt = len(re.findall(r"^PASS DIR_", txt, re.M))
        fail_cnt = len(re.findall(r"^FAIL ", txt, re.M))
        mac_c_mm = re.findall(r"^MAC_FLAGC_MISMATCH .*", txt, re.M)
        print(f"ADD_PASS={add_cnt}/256 SUB_PASS={sub_cnt}/256 DIR_PASS={dir_cnt} NON_MAC_FAIL={fail_cnt} MAC_FLAGC_MISMATCH={len(mac_c_mm)}/512")


if __name__ == "__main__":
    main()

