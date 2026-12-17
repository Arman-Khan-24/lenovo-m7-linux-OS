#!/usr/bin/env python3
"""Group process PSS using ordered executable-path rules, without summing graphics or swap into it."""
import argparse
import re
from collections import defaultdict
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("capture", type=Path)
parser.add_argument("--rules", type=Path, default=Path(__file__).with_name("linux-groups.tsv"))
args = parser.parse_args()
rules = [(name, re.compile(pattern)) for name, pattern in
         (line.split("\t", 1) for line in args.rules.read_text().splitlines()
          if line and not line.startswith("#"))]
totals = defaultdict(lambda: [0, 0, 0, 0, 0])
seen = set()
for line in args.capture.read_text().splitlines():
    row = line.split("\t")
    if row[0] != "process":
        continue
    if len(row) != 9:
        parser.exit(1, "Expected nine-column collector output\n")
    _, pid, _, _, pss, swapped, _, executable, _ = row
    if pid in seen:
        parser.exit(1, f"Duplicate PID {pid}\n")
    seen.add(pid)
    group = next((name for name, rule in rules if rule.search(executable)), "unclassified")
    bucket = totals[group]
    bucket[0] += 1
    for value, count_index, total_index in ((pss, 1, 2), (swapped, 3, 4)):
        if value.isdecimal():
            bucket[count_index] += 1
            bucket[total_index] += int(value)
if not seen:
    parser.exit(1, "No process rows\n")
print("group\tpids\tpss_coverage\tpss_KiB\tswap_pss_coverage\tswap_pss_KiB")
for group, (pids, count, pss, swap_count, swap) in sorted(totals.items()):
    print(group, pids, count, pss if count else "NA", swap_count, swap if swap_count else "NA", sep="\t")
