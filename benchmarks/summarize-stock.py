#!/usr/bin/env python3
"""Summarize completed stock runs without combining overlapping views."""
import argparse
import re
from pathlib import Path
from statistics import median

FIELDS = {
    "non_free": "Non-free incl. cache",
    "MemAvailable": "Estimated app headroom",
    "SUnreclaim": "Unreclaimable slab",
    "KernelStack": "Kernel stacks",
    "PageTables": "Page tables",
    "logical_swap_used": "Logical swap used",
    "android_used": "Android Used RAM",
    "android_kernel": "Android used kernel subtotal",
    "android_pss": "Android used PSS subtotal",
    "zram": "Physical zRAM (Android)",
}
ANDROID_USED = re.compile(
    r"^\s*Used RAM:\s+([\d,]+)K\s+\(\s*([\d,]+)K used pss\s+\+\s*([\d,]+)K kernel\)",
    re.MULTILINE,
)
ANDROID_ZRAM = re.compile(r"^\s*ZRAM:\s+([\d,]+)K physical used", re.MULTILINE)


def read_sample(run, number):
    values = {}
    for row in (run / f"memory-{number}.tsv").read_text().splitlines():
        columns = row.split("\t")
        if columns[0] in ("meminfo", "derived") and columns[1] in FIELDS:
            values[columns[1]] = int(columns[2])
    text = (run / f"android-{number}.txt").read_text()
    if used := ANDROID_USED.search(text):
        for key, value in zip(("android_used", "android_pss", "android_kernel"), used.groups()):
            values[key] = int(value.replace(",", ""))
    if zram := ANDROID_ZRAM.search(text):
        values["zram"] = int(zram[1].replace(",", ""))
    return values


def summarize(runs):
    boot_ids = set()
    reference = None
    for run in runs:
        if not (run / "complete").is_file():
            raise ValueError(f"Incomplete run: {run.name}")
        state = (run / "start.tsv").read_text().splitlines()
        boot_id = state[0]
        conditions = tuple(line.strip() for line in state if line.strip().startswith(
            ("brightness=", "rotation=", "auto_rotation=", "wifi=", "AC powered:", "USB powered:", "Wireless powered:")
        ))
        if reference is not None and conditions != reference:
            raise ValueError(f"Stock settings differ: {run.name}")
        reference = conditions
        if boot_id in boot_ids:
            raise ValueError(f"Duplicate boot: {run.name}")
        boot_ids.add(boot_id)
    print(f"{len(runs)} distinct boot(s), 5 samples per boot. Values in MiB.")
    for run in runs:
        times = [float((run / f"state-{n}.tsv").read_text().splitlines()[1]) for n in range(1, 6)]
        if any(later <= earlier for earlier, later in zip(times, times[1:])):
            raise ValueError(f"Invalid sample uptime order: {run.name}")
        print(f"{run.name} sample uptime (s): " + ", ".join(f"{stamp:.1f}" for stamp in times))
    print("Metric | " + " | ".join(run.name for run in runs))
    print("--- | " + " | ".join("---:" for _ in runs))
    samples = [[read_sample(run, n) for n in range(1, 6)] for run in runs]
    for field, label in FIELDS.items():
        summaries = []
        for group in samples:
            values = [sample[field] for sample in group if field in sample]
            if len(values) != 5:
                summaries.append(f"unavailable ({len(values)}/5)")
                continue
            summaries.append(
                f"{median(values) / 1024:.1f} [{min(values) / 1024:.1f}–{max(values) / 1024:.1f}]"
            )
        print(f"{label} | " + " | ".join(summaries))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        summarize(args.runs)
    except (OSError, ValueError, IndexError) as error:
        parser.exit(1, f"{error}\n")
