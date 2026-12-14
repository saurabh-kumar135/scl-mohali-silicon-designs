#!/usr/bin/env python3
"""
parse_stats.py — Yosys Synthesis Log Parser for RV32E Core
Target: SCL Mohali 1.2 um CMOS / eChipHub MPW Shuttle I
Project: RV32E Core (Task 003)

Analyzes Yosys logs dynamically:
  1. Cells, Flops, Latches, Logic cell counts
  2. Extracts and counts all Warning lines, reporting distinct warning strings
  3. Audits for unmapped memory primitives ($mem, $memrd, $memwr, $mem_v2)
  4. Audits for latch generation (latch count)
"""

import os
import re

LOGS = [
    ('DMEM_DEPTH=8', 'reports/yosys_generic_dmem8_task003.log'),
    ('DMEM_DEPTH=16', 'reports/yosys_generic_dmem16_task003.log'),
    ('DMEM_DEPTH=32', 'reports/yosys_generic_dmem32_task003.log'),
    ('DMEM_DEPTH=64', 'reports/yosys_generic_dmem64_task003.log'),
    ('DMEM_DEPTH=16 (No RF Reset)', 'reports/yosys_generic_dmem16_no_rf_rst_task003.log')
]

MEM_PRIMITIVES = ['$mem', '$memrd', '$memwr', '$mem_v2', '$mem_v2_rd', '$mem_v2_wr']

def parse_log(label, filepath):
    full_path = os.path.join('/home/saurabh-kumar123/tt-shared', filepath)
    if not os.path.exists(full_path):
        return None

    with open(full_path, 'r') as f:
        content = f.read()

    # 1. Warning extraction
    warning_lines = [line.strip() for line in content.splitlines() if 'Warning:' in line or 'WARNING:' in line]
    distinct_warnings = sorted(list(set(warning_lines)))

    # 2. Statistics section
    stat_marker = 'Printing statistics.'
    stat_idx = content.rfind(stat_marker)
    if stat_idx == -1:
        stat_lines = []
    else:
        stat_lines = content[stat_idx:].splitlines()

    total_cells = 0
    cell_dict = {}
    for l in stat_lines:
        if 'Number of cells:' in l:
            total_cells = int(l.split(':')[1].strip())
        tokens = l.strip().split()
        if len(tokens) == 2 and (tokens[0].startswith('$_') or tokens[0].startswith('$')):
            try:
                cell_dict[tokens[0]] = int(tokens[1])
            except ValueError:
                pass

    # Flops & Latches
    flop_dict = {k: v for k, v in cell_dict.items() if 'DFF' in k}
    latch_dict = {k: v for k, v in cell_dict.items() if 'LATCH' in k or 'DLATCH' in k}
    total_flops = sum(flop_dict.values())
    total_latches = sum(latch_dict.values())
    logic_cells = total_cells - total_flops - total_latches

    # Memory primitive check - audit against actual cell dictionary
    unmapped_mem = {k: v for k, v in cell_dict.items() if any(k == p or k.startswith(p + '_') or k.startswith(p + '$') for p in MEM_PRIMITIVES)}
    unmapped_count = sum(unmapped_mem.values())
    mem_status = f"{unmapped_count} unmapped" if unmapped_count > 0 else "0 unmapped"

    return {
        'label': label,
        'path': filepath,
        'total_cells': total_cells,
        'total_flops': total_flops,
        'total_latches': total_latches,
        'logic_cells': logic_cells,
        'flop_dict': flop_dict,
        'latch_dict': latch_dict,
        'cell_dict': cell_dict,
        'unmapped_mem': unmapped_mem,
        'unmapped_count': unmapped_count,
        'mem_status': mem_status,
        'warning_count': len(warning_lines),
        'distinct_warnings': distinct_warnings
    }

def main():
    print("=============================================================================")
    print("Yosys Synthesis Variant Statistics Summary (Task 003)")
    print("=============================================================================")
    print("| Variant | Total Cells | Flops | Latches | Logic Cells | Memory Status | Warnings |")
    print("| :--- | :---: | :---: | :---: | :---: | :--- | :---: |")

    results = []
    for label, path in LOGS:
        res = parse_log(label, path)
        if res:
            results.append(res)
            print(f"| {res['label']} | {res['total_cells']} | {res['total_flops']} | {res['total_latches']} | {res['logic_cells']} | {res['mem_status']} | {res['warning_count']} |")
        else:
            print(f"| {label} | FILE NOT FOUND ({path}) | - | - | - | - | - |")

    print("\n=============================================================================")
    print("Detailed Warning & Cell Breakdown per Variant")
    print("=============================================================================")
    for r in results:
        print(f"\n### Variant: {r['label']} ({r['path']})")
        print(f"- Total Cells: {r['total_cells']}")
        print(f"- Flops: {r['total_flops']} {r['flop_dict']}")
        print(f"- Latches: {r['total_latches']} {r['latch_dict']}")
        print(f"- Unmapped Memory Primitives: {r['unmapped_mem'] if r['unmapped_mem'] else 'None (0 unmapped)'}")
        print(f"- Total Warning Lines: {r['warning_count']}")
        if r['distinct_warnings']:
            print("  Distinct Warnings:")
            for w in r['distinct_warnings']:
                print(f"    * {w}")
        else:
            print("  * No warnings encountered.")

if __name__ == '__main__':
    main()
