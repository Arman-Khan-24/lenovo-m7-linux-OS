# Idle memory and app headroom

The hard limit is 150 MiB total idle usage, with under 100 MiB as the goal and roughly 800–850 MiB available for apps. Record bytes, decimal MB and MiB when comparing thresholds. This unit exposes 975,936 KiB, or 953.1 MiB, to Linux. A 100–150 MiB footprint on that pool leaves 803–853 MiB before any further reclaim. Report OS-visible RAM and any separately evidenced reserved memory. The marketed 1 GB is an insufficient denominator.

## Current evidence

On 26 November 2026, navigated to stock Android Home, waited 120 seconds, and verified launcher foreground and display on. USB power remained connected. This was one run on an existing uptime of about 2 h 45 min, with the VNC app previously open. Repeat from a controlled boot for a comparable M2 baseline.

| View | KiB | MiB |
| --- | ---: | ---: |
| Linux-visible physical capacity | 975,936 | 953.1 |
| Raw non-free physical RAM (`MemTotal - MemFree`) | 937,220 | 915.3 |
| `MemAvailable`, estimated app headroom | 379,560 | 370.7 |
| Android `dumpsys meminfo` Used RAM | 748,974 | 731.4 |
| Android Used PSS subtotal | 555,334 | 542.3 |
| Android Used kernel subtotal | 193,640 | 189.1 |
| Android zRAM physically allocated | 82,844 | 80.9 |
| Logical swap used | 252,668 | 246.7 |

The rows are overlapping views. Android's reported Lost RAM was −25,226 KiB, so use its summary with the raw kernel counters and document the discrepancy. A later stock capture found only 3 of 277 visible process entries had readable PSS from stock ADB. A separate stock `dumpsys meminfo` capture listed 97 userspace process PSS rows. Use that interface for stock access where supported and preserve the distinction between sources. Stock ADB also denied zRAM sysfs access, so the stock zRAM number above comes from Android's summary. The exact Linux-mode floor and GPU allocations are unknown.

## Protocol

- Use at least three comparable cold boots per mode: stock Home, Linux with the reference stack, and each optimization. Keep screen on, same brightness, Wi-Fi association, power source, orientation and thermal conditions. Close foreground apps before a run, let boot settle, and document background workload and adb access. Home should render by the end of startup. Then wait 120 seconds and take five snapshots at a recorded interval.
- Capture the global counters at each snapshot. Record raw non-free memory, reclaimable cache and slab, `MemAvailable`, swap, zRAM residency, and measured nonreclaimable/accounted memory. Report median and range with uptime, profile, git revision and package manifest. If an allocation source is unobservable, make the uncertainty explicit.
- Run `benchmarks/collect-idle.sh` from the system PID namespace for Linux. On stock Android use `adb shell sh < benchmarks/collect-idle.sh`, plus a separate filtered `dumpsys meminfo`. Record coverage and missing fields. Do not commit raw captures.
- Use PSS from `smaps_rollup`, falling back to summed `smaps`; use SwapPss separately if available. Classify one PID per group using captured PPID and an allowlist of executable or service names. Resolve ambiguous or truncated names on the device before aggregation. Report missing, racing and inaccessible PIDs.
- Track kernel slab categories, stacks, page tables, unreclaimable allocations, buffers/cache and unattributed residual. Track Android init/vendor HALs, remaining Android processes, Linux core, compositor, shell and optional daemons as PSS buckets. Separate core Wi-Fi and audio services from diagnostics and HA extras.
- Track physical zRAM allocation `mem_used_total` and logical pages swapped. Capture CMA, ION/dma-buf and Mali/vendor memtrack or framebuffer allocations where exposed. Deduplicate by buffer identity where possible. Annotate bytes already represented in mapped PSS, kernel allocations, zRAM or reserved memory. Add only independently verified disjoint bytes. Budget about 2.38 MiB per unpadded 1024×600 RGBA8888 buffer. Three such buffers cost about 7.13 MiB at the upstream 608-pixel portrait stride, before client surfaces and driver state.
- Never add RSS, sum an app's graphics figure over its mapped buffers, or treat `MemTotal - MemAvailable` as ground-truth physical use. `MemAvailable` answers the separate headroom question. Raw non-free also includes reclaimable cache. Report both views and an accounted nonreclaimable range before evaluating the limit.

## Proving a floor

Measure a dedicated Linux-mode sequence: vendor/kernel with UI stopped, then Linux core, then compositor, then shell, then audio or other required services. Keep display and wireless conditions comparable. If the vendor-only step cannot keep the screen on, label that sample and pair it with a live-HWC control. Measure the minimum fully functional profile after removing optional processes one at a time. Use a disjoint lower bound that includes required process PSS, confirmed kernel-resident memory, unique graphics allocations and zRAM where applicable. If that bound exceeds the cap, it proves the measured profile exceeds it. Claim the minimum achievable only after testing pruning and alternative userlands with hardware parity. If available headroom is below 800 MiB in the stable, fully functional test, the app-headroom goal fails for that profile.

Upstream reports about 800 MB free without defining the metric, test conditions or exact build. That suggests the target warrants testing. Stock Used PSS, swap and kernel counters cannot set the Linux-mode floor because the process mix and allocations change. The highest-leverage test is vendor/kernel residency with Zygote and SurfaceFlinger stopped, followed by full functional idle.

## Running M2

`benchmarks/await-stock-boot.sh NEW_RUN_DIRECTORY` watches the current boot ID and arms one capture. Physically power the tablet off and on, unlock it to stock Home and leave it idle. Run for three distinct boots with ADB available. The helper waits for the build and launcher checks, then settles for 120 seconds and serially captures five samples. The full stock sample takes about a minute on this tablet. The runner defaults to a 60-second minimum interval and the summary prints actual sample uptime. Stock capture is read-only.

`benchmarks/summarize-stock.py RUN1 RUN2 RUN3` rejects incomplete/duplicate boots and different recorded run-start brightness, rotation, Wi-Fi enabled or power settings. Check Wi-Fi association and posture independently. Compare headroom, raw non-free, Android PSS/kernel, and physical and logical swap as separate metrics. Avoid interpreting a cold-boot stock result as a Linux-mode estimate.

For the first approved Linux boot, keep the stock UI disabled and run `benchmarks/linux-run.sh STAGE NEW_RUN_DIRECTORY` from the Lenovo 4.9 system PID namespace with privileged process read access, after manually preparing the stage. The runner writes captures and refuses Android UI contamination or missing PID 1 PSS. Repeat each stage on three comparable boots before comparing. Keep a note of enabled services, display, charger, temperature and startup readiness beside the run. Capture stages as vendor/kernel, Linux core, compositor, shell and full functional idle. The collector reads GPU inventories when available and never sums them into PSS. It does not mount debugfs or change boot or service state.

Use `benchmarks/group-pss.py RUN/memory-1.tsv` to see resident PSS and SwapPss coverage by group. The supplied executable rules are a starting point. Review unclassified and ambiguous PIDs against the actual service manifest, then use `--rules` with an updated list. PSS, reserved memory, device allocations and compressed pages may overlap. For a defensible physical lower bound, retain only allocations whose residency and disjointness are established. Record the remainder as unknown.

## Three cold-boot stock results

Three physical power cycles were confirmed by the operator and three distinct boot IDs. Each run waited 120 seconds after verified Home focus and recorded five samples with the display on. Run-start brightness was 255, Wi-Fi enabled, auto-rotation enabled with user rotation 0, and USB power connected. The first snapshot was at 170.7–191.3 seconds uptime. The actual start-to-start spacing across the runs was 59.4–64.2 seconds due to ADB collection and the on-device dump workload. Sample ranges below are within each boot. Raw logs stay outside Git.

| MiB, median [range] | Boot 1 | Boot 2 | Boot 3 |
| --- | ---: | ---: | ---: |
| Estimated available app headroom | 369.6 [368.2–371.9] | 393.1 [378.3–395.5] | 382.8 [379.3–386.2] |
| Non-free physical RAM including cache | 925.0 [921.9–930.7] | 924.6 [921.9–926.8] | 924.2 [920.1–924.7] |
| Android Used RAM | 658.7 [658.1–661.6] | 675.0 [654.9–682.2] | 677.0 [671.5–679.3] |
| Android Used PSS | 471.0 [470.4–474.0] | 481.3 [467.2–488.5] | 485.3 [479.8–487.6] |
| Android used kernel subtotal | 187.6 [187.6–187.7] | 193.7 [187.7–193.7] | 191.7 [190.8–191.8] |
| Physical zRAM from Android | 46.0 [45.9–46.0] | 56.4 [46.4–56.4] | 53.4 [53.3–54.9] |
| Logical swap used | 150.6 [150.6–150.8] | 157.2 [156.9–177.1] | 184.2 [182.2–186.1] |

The 4.9 kernel exposed unreclaimable slab, page tables and kernel stacks in `meminfo`. Stock ADB did not provide a global GPU buffer inventory or broad `smaps` access. Android PSS and the Used RAM subtotals above come from Android's privileged summary. No Linux-mode, vendor-only or target-device optimization figures were measured.
