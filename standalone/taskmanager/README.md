# Native Task Manager application view

Based on XFCE Task Manager 1.6.0, with upstream copyright headers and GPL-2.0-or-later licensing retained in the sources and `src-tree/COPYING`. These third-party sources are not covered by the repository's MIT license.

The existing interface gains application grouping, aggregate CPU and proportional RAM totals, expandable member processes and a Details view. The ARMv7 stock kernel predates smaps_rollup; task-manager-linux.c falls back to summing smaps Pss fields. Missing/partial readings are marked instead of silently substituting RSS.

`build.sh` builds on a machine with GTK3, libwnck3, libxfce4ui, xfconf, X11 and Xmu development packages. Run it inside an ARMHF build environment for the tablet. `test.sh` builds host-side ASan/UBSan grouping and memory-parser regressions. Eight tests passed in the physical tablet work session; the ARM binary was built separately and launched on the tablet. Build artifacts are excluded from Git.

`applications-view.patch` preserves the original desktop customization patch; `src-tree` and `tests/grouping.c` contain the current ARM-compatible implementation.
