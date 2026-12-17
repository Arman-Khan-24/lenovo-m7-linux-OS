# M0 audit and M1 laptop baseline

Audited 26 November 2026 on Arch Linux x86-64. All 54 tracked files at `b785c577c35a80768d97ca2aaf7f333c49b82d19` were inspected by module. The fork and upstream `main` resolved to that same commit. The working branch is `dev/m0-m1-baseline`. The existing implementation and MIT license are preserved.

## Repository and runtime

| Path | Implementation |
| --- | --- |
| [Build scripts](../scripts/) | `make-rootfs.sh` installs the baseline packages into Bookworm slim ARMv7 via Docker/binfmt. `fetch-halium.sh` extracts four libraries from a LuneOS Halium 9 Nexus 4 image using `simg2img.py` and debugfs. `build-libhybris.sh` pins libhybris `7079712` and assumes Halium Android headers. `build-wlroots-cage.sh` pins Droidian bookworm `599e4aa` and Cage `aa91af3`. The mutable Debian tag, headers branch, live apt archive, and unchecked Halium archive need explicit inputs for repeatable graphics builds. A fresh source tree avoids reapplying patches. |
| [Boot hooks](../magisk-module/m7linux/) | Android init remains PID 1. `post-fs-data.sh` reads mode markers and detaches `linux-boot.sh`. The latter stops boot animation, both Zygote names and SurfaceFlinger for 60 seconds, selects whether to keep HWC, turns on the backlight, brings up Wi-Fi, mounts the chroot, starts SSH, then selects GPU Qt, Cog, or fbdev X11. Optional media startup follows. Boot recovery uses a one-shot Android marker, Volume Up and a five-minute watchdog. |
| [Chroot and session wrappers](../scripts/) | `chroot.sh` mounts proc, sysfs, dev, vendor and system, adjusts policy routing, and supplies apt/DNS defaults. It differs from the boot hook's mounts, which also create runtime tmpfs. `hybris-env.sh` sets separate host and Bionic library paths. `qt-start.sh` and `gpu-cog.sh` run the compositor with hwcomposer EGL, then the client with Wayland EGL. `udev-fake.sh` seeds event1/event2 metadata and a rotation matrix. `frp-unlock.py` and `make-para.py` are installation tooling for partition images, outside the laptop workflow. |
| [Graphics patches](../patches/) | libhybris reports unknown buffer age and selects the correct client Wayland display for WPE buffer export. wlroots uses an EGL pbuffer, suppresses partial HWC damage, and uses `glFinish()` before swap. Cage adapts the mixed wlroots API, permits root, disables direct scan-out, and forwards `wl_touch.frame`. Preserve those behaviors in the replacement compositor until measured otherwise. |
| [Qt example](../examples/qt/) | Qt 5.15 Quick, explicit RGB888 format, touch and animation demo, and a GStreamer video-only RTSP texture via `LiveVideo`. Video resources belong in the demo or a foreground app. |
| [Android helpers](../android-side/) | ARMv7 API 28 NDK build. `binderpool.cpp` starts a Binder callback pool using the platform ABI. `m7cam` uses Camera2 and MediaCodec, with an Android 9 OMX path. `m7audio` uses AAudio without MMAP and can capture mic data to a FIFO. The media wrapper starts Halium `minimediaservice`, a camera helper and the speaker bridge together. The Android 10+ `fakeperm` helper is built only for arm64. A separate legacy sensor HAL probe exists outside the standard helper build. |
| [Linux services](../services/) | PulseAudio null-sink monitor sends PCM to the Android audio bridge. GStreamer republishes camera H.264 as authenticated RTSP. `tablethw.py` handles input, brightness, standby, battery, vibration, LEDs and sensors with MQTT and a loopback HTTP interface. `m7bt.py` provides passive BLE scans and ESPHome proxy, with mDNS and an IP allowlist. These are optional services in the product idle profile. |

The Linux boot marker is currently cleared after the SSH command returns, even on failure and before the desktop starts. Mark success after compositor readiness, a rendered shell frame and an input health check. Test rollback on compositor exit, missing HWC and absent Wi-Fi. Consolidate the mount setup when changing boot, including safe retry after partial mount failure. Keep Android mode stock when the Linux marker is absent. Treat the boot hook's finite stop loop as an upstream behavior to measure across repeated boots.

## What exists and what the desktop needs

| Area | At audited commit | Option A desktop |
| --- | --- | --- |
| Session and windows | Cage single fullscreen client, plus upstream fbdev/i3 fallback | Multiple native Wayland clients, touch focus, close/switch, popups, rotation and recovery |
| Shell | Demo clock, FPS, animated square, touch marker, optional RTSP | One Qt Quick shell for status, dock, application search, quick settings, notifications and themes |
| Input | Fake udev records, calibrated touch and touch frame patch | Stable input matching by device identity, orientation tests, text-input and OSK |
| Controls | HA-oriented MQTT/HTTP, raw BLE scanning and Wi-Fi setup scripts | Local hardware API with validated per-control setters. Laptop mock, tablet adapter around existing interfaces |
| Apps | Qt demo and trusted-site Cog kiosk | On-demand file manager, terminal, browser, settings and keyboard. Independent app lifecycles |
| Audio and camera | Shared helper startup, separate TCP/RTSP and PulseAudio paths | Audio-only session path with verified Binder dependencies. Camera, RTSP and mic capture on demand |
| Measurement | FPS demo and rough free-RAM anecdote | System-wide physical memory, per-process PSS, graphics, swap and comparable stock/desktop runs |

The upstream Cog command uses WebKit as root with its sandbox disabled. Keep it limited to trusted kiosk workloads. Public browsing requires a supported security boundary and an updated engine. Treat user namespaces, an unprivileged app account, and practical engine support on ARMHF/kernel 4.9 as validation items. Electron/Chromium and resident browser engines create avoidable idle cost.

## Desktop selection

1. Reproduce patched Cage as the hardware control. In parallel, use the same Qt Quick 5.15 API in a laptop Wayland session. Desktop prototype uses Weston software composition to test ARMHF userspace and client protocol only.
2. Evaluate labwc against the exact Droidian wlroots API, including xdg-shell, layer-shell, text-input/virtual-keyboard and touch frame behavior. The checked labwc source at version 0.20.3 requires wlroots 0.20.1–0.20.x, while the pinned Droidian tree exposes an older mixed 0.12/0.13 API. Choose a source-compatible lean stacking compositor if one passes the build and protocol gates. Otherwise prototype a small compositor on the pinned backend, then evaluate the cost of rebasing the HWC backend as a separate project.
3. Keep the shell as a separate client, with one process owning bar, dock, launcher, notifications and settings. Use layer-shell exclusive zones for bar and dock. Start with two independently focused xdg-shell clients and no XWayland. Verify z-order, touch, popups and app exit before adding more surfaces. Use an OSK only when needed and verify that it can input into a second client.
4. At 1024×600, use 44 px touch targets, readable text, opaque surfaces and limited translate/opacity transitions. Live Android DispSync gives 23.369945 ms, around 42.8 Hz. Verify actual HWC presentation timestamps, avoid continuous idle animation, and budget a single frame around 23 ms. FPS from the upstream demo is a render rate observation.
5. First end-to-end tablet flow: open search, launch Files, open Terminal alongside it, change brightness from the bar, use the on-screen keyboard, then close both apps and return to idle. The laptop prototype covers opening Settings through search and changing mock controls and theme.

## Userspace comparison

| Candidate | Graphics and applications | Idle, boot, disk and maintenance |
| --- | --- | --- |
| Debian 12 ARMHF baseline | Upstream's glibc ARMHF, Qt 5 GLES packages, Bionic bridge and packaged apps. Compatible build reference. | Laptop builds measure archive size. Target idle PSS and start time depend on which services actually run. Signed package snapshots simplify reproduction. |
| Minimal Debian ARMHF + BusyBox | Retain glibc, the exact graphics tree and needed vendor interfaces. Use BusyBox for selected utilities and DHCP if feature parity passes. Start supervised services directly from Android's Linux-mode handoff. | Leading experiment. Removing an unused package reduces disk and updates. Stop or lazy-start processes to reduce idle RAM. Measure rollback and recovery when dropping SSH from normal mode. |
| Buildroot + glibc | Can cross-build Cortex-A7 hard-float Qt/Wayland dependencies, but needs custom recipes and patches for libhybris, Android headers, Droidian wlroots and EGL integration. Match kernel 4.9 headers/runtime compatibility and kernel syscall availability. | Potential disk and boot improvement. Measure same resident process set, retention of handlers and tooling, security update process and rebuild cost. |
| Buildroot + musl or BusyBox-only | BusyBox supplies commands, while Qt, Wayland, app libraries and vendor shims still require separate integration. musl changes the host libc and TLS/dynamic loader assumptions used by libhybris and breaks direct reuse of Debian glibc packages. | Highest porting cost. Run only as a separate experiment after the glibc baseline. Require EGL, HWC, app and hardware parity before considering it. |

Use identical hardware, display state, service availability and app workload for comparisons. Record boot-to-first-render and boot-to-input-ready, per-group PSS and system totals, archive plus extracted bytes, hardware pass/fail and maintenance effort. Build a minimal Debian profile first. Compare Buildroot glibc only if measurable gains justify maintaining a second packaging system.

## Stages and exit evidence

| Stage | Evidence required |
| --- | --- |
| M0 | Fork, exact firmware IDs, live HAL and partition inventory, compatibility and recovery gaps. |
| M1 | Pinned baseline archive, package manifest, ARMHF smoke, 1024×600 Wayland render and interactive laptop shell. Separate build-only verification of the vendor-facing patch chain where feasible. |
| M2 | Repeated stock home measurements and instrumented Linux-mode measurement plan. Physical Linux-mode rows require M7–M9 authorization and are collected on the first approved test boot. |
| M3 | Rebuild Debian with fewer resident services and optional BusyBox utilities, compare Buildroot glibc separately, retain hardware parity gates. |
| M4 | Wayland compositor showing two independent clients, with touch, rotation, popups, layer-shell and OSK protocol checked. |
| M5 | Complete shell and app flow, hardware API, light/dark, settings, notifications and accessibility. |
| M6 | Reduce compositor/shell surfaces and resident services. Prove idle headroom and responsiveness using the same benchmark across iterations. |
| M7 | Close exact-firmware gaps and finish backup and restore evidence before any device install. |
| M8 | Review scoped rollout, abort triggers, stock restoration plan and obtain explicit authorization before destructive actions. |
| M9 | One-shot Linux session, stock rollback check, repeatability, GPU, touch, Wi-Fi, audio and idle measurements. Move to persistent Linux boot only after validation. |

See [firmware compatibility](16-firmware-compatibility.md), [benchmark protocol](17-idle-memory.md) and [laptop build and verification](18-laptop-baseline.md).
