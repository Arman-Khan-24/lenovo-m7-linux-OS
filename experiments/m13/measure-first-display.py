"""Measure ARMHF software-rendered Cage and Qt as QEMU host processes."""
import csv
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time


def first_frame(trace, process, started):
    attached = set()
    committed = set()
    swapped = False
    for_line = re.compile(r"wl_surface@(\d+)\.(attach\(wl_buffer@|commit\()")
    while time.monotonic() - started < 50:
        line = trace.readline()
        if line:
            swapped |= "M13_FRAME_SWAPPED" in line
            match = for_line.search(line)
            if match:
                surface, event = match.groups()
                if event.startswith("attach"):
                    attached.add(surface)
                elif surface in attached:
                    committed.add(surface)
            if swapped and committed:
                return round((time.monotonic() - started) * 1000)
        else:
            if process.poll() is not None:
                raise RuntimeError(f"Cage exited before a frame ({process.returncode})")
            time.sleep(0.02)
    raise RuntimeError("No Qt frame swap and Wayland buffer commit within 50 seconds")


def snapshot(group):
    rows = []
    for directory in Path("/proc").iterdir():
        if not directory.name.isdecimal():
            continue
        try:
            if os.getpgid(int(directory.name)) != group:
                continue
            argv = (directory / "cmdline").read_bytes().split(b"\0")
            if b"/opt/wlr/bin/cage" in argv[:2]:
                name = "cage"
            elif b"/root/qml/m7-launcher" in argv[:2]:
                name = "qt"
            else:
                name = "other:" + os.fsdecode(argv[0])
            totals = {}
            for line in (directory / "smaps_rollup").read_text().splitlines():
                key, _, value = line.partition(":")
                if key in ("Rss", "Pss", "SwapPss"):
                    totals[key] = int(value.split()[0])
        except (FileNotFoundError, ProcessLookupError):
            continue
        rows.append((directory.name, name, totals["Rss"], totals["Pss"], totals.get("SwapPss", "")))
    roles = {row[1] for row in rows}
    if not {"cage", "qt"} <= roles:
        raise RuntimeError(f"Incomplete profile sample: {rows}")
    return rows


def main(root, results):
    with (results / "memory.tsv").open("x") as memory, (results / "frames.tsv").open("x") as frames:
        samples = csv.writer(memory, delimiter="\t", lineterminator="\n")
        samples.writerow(("run", "sample", "since_launch_ms", "pid", "role", "rss_kib", "pss_kib", "swap_pss_kib"))
        timings = csv.writer(frames, delimiter="\t", lineterminator="\n")
        timings.writerow(("run", "launch_to_observed_frame_ms"))
        for run in range(1, 4):
            log = results / f"session-{run}.log"
            with log.open("x") as output, log.open(errors="replace") as trace:
                started = time.monotonic()
                process = subprocess.Popen(
                    ["chroot", root, "/root/m13/first-display.sh", "headless"],
                    stdin=subprocess.DEVNULL, stdout=output, stderr=output, start_new_session=True,
                )
                try:
                    elapsed = first_frame(trace, process, started)
                    timings.writerow((run, elapsed))
                    frames.flush()
                    print(f"Run {run}: observed frame after {elapsed} ms", flush=True)
                    time.sleep(5)
                    for sample in range(1, 6):
                        if sample > 1:
                            time.sleep(2)
                        if process.poll() is not None:
                            raise RuntimeError(f"Cage exited before idle sample {sample}")
                        stamp = round((time.monotonic() - started) * 1000)
                        for row in snapshot(process.pid):
                            samples.writerow((run, sample, stamp, *row))
                        memory.flush()
                finally:
                    try:
                        os.killpg(process.pid, signal.SIGTERM)
                    except ProcessLookupError:
                        pass
                    try:
                        process.wait(timeout=4)
                    except subprocess.TimeoutExpired:
                        os.killpg(process.pid, signal.SIGKILL)
                        process.wait()


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
