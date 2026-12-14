# Custom Silicon & RISC-V RTL Designs (PDK-Free Public Showcase)

This repository contains the clean, PDK-free **behavioral Verilog RTL** and **self-checking testbenches** for four custom silicon IC designs verified and submitted under the **eChipHub–SCL 1.2 µm MPW Shuttle-I** programme (MeitY / ISM / NIELIT).

> **Note:** Proprietary foundry PDK files, standard-cell libraries (`.lib`/`.lef`), and foundry-merged `.gds` layouts are intentionally excluded.

## Designs Included
1. **`rtl/riscv_tiny/riscv_tiny.v` (`OS0290`)** — Compact 32-bit RISC-V (`RV32E`/`riscv_tiny`) processor core.
2. **`rtl/uart_pwm/uart_pwm_soc.v` (`OS0267`)** — Peripheral SoC integrating a UART transmitter and PWM controller.
3. **`rtl/alu4_mac/alu4_mac.v` (`OS0289`)** — 4-bit ALU and Multiply-Accumulate (MAC) datapath unit.
4. **`rtl/tracer/tracer_top.v` (`OS0251`)** — Top-level hardware tracer / counter design.

## Verification
All RTL modules and testbenches (`tb/`) are verified with **Icarus Verilog (`iverilog`)** and Python reference models (`tb/ref_alu4_mac.py`, `tb/ref_riscv_ext.py`).
