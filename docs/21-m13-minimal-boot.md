# M13 · Minimal native first display and memory floor

**GO for the isolated first-display profile on Arch. NO-GO on claiming the tablet memory target.** The profile rendered in ARMHF emulation. The Lenovo kernel and Android init remain the planned base, and Debian uses the existing Android vendor graphics stack. This is the Option A hardware path. M13 made no changes to the shipped boot hooks, graphics patches or runtime archive, and ran no tablet commands.

## First-frame dependency map

| Stage | Required path | Scope and evidence |
| --- | --- | --- |
| Android boot and handoff | Lenovo 4.9 kernel, Android init as PID 1, ueventd, mounted `/data`, `/system`, `/vendor`, vendor startup and the existing privileged Magisk hook | `post-fs-data.sh` consumes the one-shot marker and starts the payload with `setsid`. Keep the watchdog, one-shot return and key path for any separately approved trial. The reference payload suppresses boot animation, Zygote, secondary Zygote and SurfaceFlinger during its first 60 seconds of polling. Validate that they stay down when benchmarking. [Selector](../magisk-module/m7linux/post-fs-data.sh) · [Payload](../magisk-module/m7linux/linux-boot.sh) |
| Vendor graphics and panel | Binder and manager infrastructure, HIDL/hwbinder registry, `vendor.hwcomposer-2-1`, composer 2.1, allocator 2.0 and passthrough mapper/gralloc, Mali device and EGL/GLES blob | The source retains/restarts HWC in GPU mode and unblanks fb0 and sets the LCD backlight. Keep the Binder device nodes and manager services, init dependencies, and existing thermal and power services. The exact vendor process closure after SurfaceFlinger stops is still unknown. [Stock graphics evidence](16-firmware-compatibility.md) · [Hybris bootstrap](07-gpu-libhybris.md) |
| Chroot boundary | Existing mounts for proc, sysfs, dev, devpts, tmpfs runtime paths and the Android system/vendor binds, plus clean ARMHF process environment | Use the boot payload mount layout and BusyBox chroot. The separate interactive wrapper also sets DNS, apt and policy routing. Those steps are outside the frame path. [Boot mounts](../magisk-module/m7linux/linux-boot.sh) · [Interactive chroot](../scripts/chroot.sh) |
| Compositor and app | Cage and pinned patched wlroots, `hwcomposer,libinput` backend selection, libhybris with Halium Bionic and HWC compatibility libraries, Qt Wayland EGL and one Qt Quick client | The archived Qt script sets the HWC EGL platform for Cage and the Wayland EGL platform for the Qt client, creates the socket directory and seeds the touchscreen/keypad udev database for `seat1`. libinput and input metadata stay in the usable profile. A touch event is unnecessary to render the static first frame. [Qt launcher script](../scripts/qt-start.sh) · [Input metadata](../scripts/udev-fake.sh) · [Library paths](../scripts/hybris-env.sh) |
| Health and rollback | Boot logs and the existing fallback | The Qt frame swap and Wayland commit are separate from SSH or process creation. The upstream script currently clears its fallback marker after the SSH command, before Qt launches. A future first-display-only staging run should retain the bounded watchdog independently of SSH, preserve the one-shot return and keep the production path intact. The physical key and fallback behavior remain untested on this unit. [Fallback analysis](20-first-linux-boot.md#30-november-2026-follow-up--readback-preparation-and-first-display-fallback) |

### Startup and optional profiles

- **First display.** Keep the existing Android and vendor startup, display bring-up and chroot mounts. From the prepared ARMHF chroot, `first-display.sh hwcomposer` delegates to the existing archived HWC launcher with the static `FirstDisplay.qml` demo. The scripts are staged only in the experiment. The current Android hook still starts networking and SSH before Qt. A future approved comparison must invoke the experiment from a separately staged handoff after mounts and HWC, before those optional Linux processes.
- **Network and debug.** Leave the Android WMT startup chain alone. The Debian Wi-Fi association, WPA supplicant, DHCP, policy routing and SSH are absent from the first-display process set. Bring them up separately using the existing network and SSH paths when needed and measure their delta. Prepare a usable diagnostic channel before a physical trial.
- **Media.** Leave the optional `autostart-media` hook and Linux audio/camera wrappers inactive for first display. Camera capture and codec, its RTSP server, PulseAudio and Android audio bridges are separate opt-in workloads. Keep Android vendor daemons unchanged pending a verified control frame. The current Qt executable still links GStreamer and calls `gst_init()`. The static demo does not instantiate `LiveVideo` or create an RTSP pipeline. Treat GStreamer core libraries as dependencies of this binary. [Qt executable source](../examples/qt/m7-launcher.cpp) · [Camera](12-camera.md) · [Audio](13-audio.md)
- **Automation and app workloads.** Keep `m7bt.py`, MQTT, Home Assistant integrations, the `tablethw` hardware bridge, sensors and browser/Cog out of the minimal session. Keep the existing scripts available. No systemd, udevd or desktop service manager is launched by the chroot profile. [Hardware services](14-hardware-services.md) · [App profiles](09-apps.md)

## Arch measurements

QEMU user-mode 7.2.0 with Cortex-A7, Arch kernel 6.18.60-1-lts, private user, mount, network and PID namespaces. The runner reused the existing ARMHF namespace helper and extracted a fresh copy into private tmpfs. It used the archived libhybris/wlroots/Cage binaries and Qt launcher. The host backend used llvmpipe for headless Cage and Qt Quick software rendering. The hardware backend remains available via the existing launcher.

Each of three independent process launches produced a Qt frame-swapped signal and a Wayland buffer attach and commit. Elapsed time from chroot process launch to observing both was **6.351, 5.187 and 4.457 seconds**. This includes QEMU process startup and log polling. Kernel boot, HWC readiness and panel presentation were outside the test. Existing headless output-damage errors were still logged. The single-window test passed. Multi-window behavior was outside this run.

Idle sampling started five seconds after the observed frame, with five snapshots per run about two seconds apart. These are host `/proc/PID/smaps_rollup` figures, grouped by the experiment process group.

| Application or service | Median RSS MiB [range] | Median PSS MiB [range] |
| --- | ---: | ---: |
| Cage, wlroots, Mesa/llvmpipe and QEMU | 173.11 [162.52–173.81] | 167.23 [158.45–167.93] |
| Qt launcher, Qt Quick software backend and QEMU | 75.40 [71.47–78.70] | 69.57 [67.34–72.87] |
| Both, sum of per-snapshot PSS | — | 237.09 [225.95–240.63] |
| Other processes in the profile group | None observed in 15 snapshots | None observed in 15 snapshots |

SwapPss was zero for both processes at all snapshots. The host profiler, namespace wrapper, tmpfs and kernel/cache use are outside the table. Host PSS includes emulation/JIT and software rendering. It gives no tablet compositor, Mali buffer or system-wide headroom estimate.

The original tar is **331,632,640 bytes (316.27 MiB)** and the SHA-256 still matches `0696e7f5c3dc898c897488c70eded36df89e6e2f6de299c70c7028cc0cf689ef`. The extraction before adding the experiment files measured **325,209,437 apparent bytes (310.14 MiB)** and **343,576,576 allocated bytes (327.66 MiB)** on tmpfs. `dpkg-query` reports **231 installed packages** and **387,646 KiB (378.56 MiB)** of package Installed-Size metadata. The package figure and the tmpfs measurements are separate accounting views. Profile minimality comes from its process set. Package files remain in the experiment copy to preserve the known graphics dependency set.

To repeat from the checkout on Arch, use a new results directory.

```sh
bash experiments/m13/measure-first-display.sh \
  "$HOME/.cache/m7-dev/runtime-touch.8I7kP2j9/debian-armhf-halium-cage-qt.tar" \
  "$HOME/.cache/m7-dev/bin/qemu-arm-static" \
  "$HOME/.cache/m7-dev/m13-repeat"
```

Recorded logs, samples and the package manifest are in `~/.cache/m7-dev/m13-235001-results/`. Shell syntax and Python parsing passed. The three-run harness completed with exit 0.

## Tablet budget and decision

953.0625 MiB of OS-visible RAM gives a `MemTotal - MemAvailable` gap of **173.0625 MiB** at the 780 MiB minimum and **153.0625 MiB** at the 800 MiB ideal. This is a headroom metric. Build a separate disjoint resident-memory inventory and account for unobservable allocations explicitly. [Benchmark method](17-idle-memory.md)

| Bucket | Native budget evidence and unknowns |
| --- | --- |
| A · Kernel and retained Android/vendor | Unknown under Linux handoff. Stock Android's three per-boot kernel subtotals were 187.6–193.7 MiB and headroom medians were 369.6–393.1 MiB. The stock process mix, graphics, cache and swap differ. Measure slab, stacks, page tables, remaining Android PSS, OS-visible reservations and physical zRAM separately. |
| B · Hardware graphics and panel | Unknown Mali/ION/CMA or dma-buf residency, HWC/gralloc pools, panel/framebuffer count and PSS overlap. A 608-stride × 1024 × 4-byte surface is 2.375 MiB by geometry. Three such allocations would be 7.125 MiB if present. Actual count, formats, extra buffers, reservation and residency need evidence. |
| C · Cage/wlroots | Native PSS unknown. Measure with actual HWC EGL and libinput. Account for shared libraries using PSS and avoid adding already mapped graphics buffers. |
| D · Qt Quick client | Native PSS unknown. Measure the headroom and PSS delta from adding the same static demo. Texture and shader caches, font pages and runtime library sharing are unknown. |
| E · Essential background | Native diagnostic/launcher overhead, retained logging, init helpers and other service residency unknown. Count by PID once. Cover transient startup separately. |
| F · Optional features | The experiment starts none of the separate Linux service profiles. Native deltas for network, SSH, media, automation and browser remain unknown. Vendor daemons may stay present in the control. |

**Optimizations to test:** bring the reference frame up before network waits, keep the first scene static, add only the optional services the workload needs, then test a separate Qt launcher without GStreamer after verifying ABI and functionality. Simulate dependency removals in a disposable copy before removing packages. Keep EGL, Wayland Qt plugins, fonts, Hybris and HWC support. Disk/package savings require separate resident-memory measurements. Change one vendor service only after a working reference frame and evidence of its role, then retest display, input and return behavior.

**780 MiB and 800 MiB are both NO-GO as verified targets.** A plausible route remains measuring a lean vendor baseline after Android UI shutdown, deduplicating the required display allocations and keeping Linux daemons opt-in. The stock numbers show the budget is tight. They cannot establish a native lower bound. On a separately authorized successful native run, first verify a visible physical frame and normal return. Compare stage snapshots from vendor/kernel through HWC/Cage to one Qt client. Then run three comparable cold boots with the display on, wait 120 seconds after the final scene settles and take five samples per boot. Assess stable `MemAvailable` against 780 MiB minimum and 800 MiB ideal. Report residency separately and carry unknown allocations forward.
