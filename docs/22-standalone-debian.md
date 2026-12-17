# Standalone Debian implementation record

Goal changed by the user on 2026-12-05. This supersedes the Android + Debian chroot + AVNC architecture as the final solution. Historical reports retain their original dates and scope.

## Reuse and evidence

- Complete prior session: `/home/aakaa/.codex/sessions/2026/12/03/rollout-2026-12-03T11-47-15-01a23a8c-cd32-75e0-96f1-34d10e415e7f.jsonl`.
- Latest engineering handoff: `/home/aakaa/Projects/work/m7-hybrid-root.KGNFV3dI/HANDOFF-FOR-NEXT-AI.md`. This corrects the older memory summary: Magisk was eventually fixed, Debian applications ran, and the user confirmed Bluetooth keyboard functionality through the Android-hosted desktop.
- Physical standalone artifacts: `/home/aakaa/Projects/work/m7-persistent.orLAFg`. Read `evidence/INDEPENDENT-BOOT.md`, `evidence/INTEGRATION-PROGRESS.md` and the original transcript together. Some normal-boot tests failed, then AVB configuration changes allowed storage boots. Neither the early failures nor later partial successes prove a finished usable OS.
- Proven Debian RAM boot: `/home/aakaa/Projects/work/m7-debian-native.y2d851d6/RESULT.md` and existing `out/` images. Reuse kernel/header placement and USB ACM console; do not repeat the failed LK patch or RNDIS experiment.
- Exact firmware and extracted vendor material: `/home/aakaa/Projects/work/m7-m33.a7j5ypbz/kit/`. Wrapped `*-sign.img` files are not directly flashable boot images; parsed files and their manifests already exist.
- Existing desktop packages/configuration: `/home/aakaa/Projects/work/m7-hybrid-root.KGNFV3dI/`. Reuse Xorg/fbdev/libinput, Openbox/tint2 and ordinary Debian applications, excluding AVNC/Xtigervnc from the standalone session.

Private continuation workspace: `/home/aakaa/Projects/work/m7-standalone-continuation-20261205/`. It contains an index of all 1,880 user/assistant/tool events from the prior session and same-device backups. Do not publish the transcript, calibration images, device identifiers or access keys.

## Current physical baseline: 2026-12-05

Read-only ADB inspection verified the intended TB-7305F is connected, `su` returns uid 0, Android boot completed in recovery mode, and PID 1 is Android init. The installed system is still the Android-hosted environment.

`/data` is unencrypted F2FS on the userdata partition. This may permit an independent Linux root stored on userdata without overwriting Android system, but that boot/mount path has not been tested. It must not be described as established.

Read-only backups of boot, recovery, para, vbmeta, nvram, nvdata, protect1, protect2 and proinfo were captured privately. Each host image matched a second on-device SHA256 read. This is preservation of named regions, not a claim of a complete eMMC/RPMB backup or a guarantee of recovery. Do not overwrite these originals.

## Component gates

| Component | Reusable evidence | Required standalone acceptance |
| --- | --- | --- |
| Boot / PID1 / rootfs | Stock kernel, custom ARMHF PID1, RAM boot, past ext4 persistence | Repeatable independent boot with checked root selection, clean shutdown, recovery escape and persistence; no Android PID1 |
| Display | Physical mtkfb 600x1024, stride 2432, 32 bpp; Debian Xorg/fbdev installed | Direct multiwindow desktop visible on panel, no Android compositor/viewer; no unsafe framebuffer mode changes |
| Input | mtk-tpd/mtk-kpd evdev; prior synthetic udev records | Touch calibration, keyboard, pointer/click and damaged-panel limitations tested physically |
| Wi-Fi | Exact WMT modules/firmware; Android initializes wlan0 | Resolve vendor loader/linker dependencies, then one Linux network owner; association, DHCP, DNS/HTTPS and reconnect |
| Bluetooth | Vendor bt_drv and /dev/stpbt; Android HID worked | Controller integration and Classic HID under Linux; pair, type/click and reconnect after reboot |
| Audio | mt-snd-card and exact vendor HAL | Safe speaker/microphone operation without Android audioserver/framework; avoid known kernel-crashing ALSA mmap path |
| Power | Battery/thermal telemetry, kernel charger thread | Safe charging, idle, power button, shutdown and sustained thermal checks |
| Desktop/apps | Existing Openbox/tint2, xterm, file manager/editor, Git/Python/browser | Real window movement, file create/save/reopen, terminal typing, HTTPS and combined workload on physical tablet |

## Known constraints; do not repeat failed shortcuts

- Stock kernel has CONFIG_BT disabled. BlueZ cannot directly create a normal kernel HCI controller; /dev/stpbt BLE proxy support is not equivalent to Classic HID. Determine whether a compatible module can be built for the exact kernel, or a minimal vendor userspace controller/host integration is required.
- Vendor wmt_loader segfaulted when run with an incomplete/mixed Android dependency environment. Trace the exact dependency closure or replace its small initialization duties; repeating the same invocation is not progress.
- Direct display while retaining Android Bluetooth framework caused system_server/display watchdog failures. Stopping SurfaceFlinger while leaving framework dependencies alive is not a standalone solution.
- Do not unload WMT modules or change framebuffer formats arbitrarily. Prior evidence records watchdog/kernel crash risks.
- The under-200 MiB idle / about-800 MiB available target is a full functional-system target. Earlier minimal incomplete-hardware memory readings do not meet acceptance.

## Execution order

1. Preserve current recovery/calibration and inventory actual artifact dependencies.
2. Reuse the proven RAM boot and USB ACM path to validate an independent root without overwriting the working stock system/recovery.
3. Establish direct Xorg/Openbox display and evdev input, then replace WMT initialization dependencies and validate Wi-Fi.
4. Resolve Bluetooth host/kernel integration and safe audio; test each component physically.
5. Validate cold boot, persistence, shutdown, recovery, normal applications and sustained hardware parity before changing the default boot path or declaring the OS usable.

No standalone component is promoted to passed based solely on binary presence, simulations, a successful build, upstream claims or Android-hosted operation.

## Physical continuation results: 2026-12-05

- RAM-only boot of `RAM-ONLY-userdata-debian-v2.img` passed using the unchanged stock kernel and installed Debian directory on unencrypted userdata as the system root. `/proc/1/comm` was `m7-init`, and `/proc/mounts` showed the F2FS root. No Android init/framework or VNC server was running. Boot, recovery and system partitions were not flashed.
- Direct Xorg/fbdev + Openbox/tint2 ran on the panel. The user confirmed the desktop and tapping worked, while emphasizing damaged touch areas and inability to fully test without the phone keyboard/mouse. Actual framebuffer scanout was captured privately. This is display/basic-touch acceptance, not full input/application acceptance.
- Minimal desktop `MemAvailable` was 901636 KiB before radio services. Do not use this as the complete functional-system memory result.
- Debian udevd 252 started physically and Xorg was changed to normal libinput hotplug. The earlier static event3 assumption was removed from the standalone Xorg configuration.
- Exact stock Bionic libraries eliminated the previous userspace `wmt_loader` segfault. Running that loader twice in one boot caused a kernel NULL dereference in SDIO unregistration. The crash log was recovered from pstore after Android returned. `wmt-init.sh` now has a once-per-boot attempt guard, and no driver unloading is permitted.
- A subsequent clean boot completed WMT initialization. A small Bionic property-area helper supplied the documented completed-stage values without Android init or framework. `wmt_launcher` configured the transport, WLAN firmware loaded and `wlan0` appeared. There is no accepted association/DHCP/DNS/HTTPS result yet, and Wi-Fi calibration has not been integrated.
- The exact native `hwservicemanager` and MediaTek Bluetooth HIDL HAL run under Linux. A native host reusing the existing M32 ABI and HID profile code enabled the real controller and reached ACL connections to the user's phone. No HID evdev device or usable keyboard/mouse has been established.
- The physical controller reports MediaTek's default Bluetooth address instead of the board address. Exact `BT_Addr` calibration is present and its first six bytes match the preserved Android adapter address. A read-only nvdata mount and an isolated writable copy were tested; original calibration partitions were not written. `vendor.service.nvram_init=Ready` and the HAL's address properties alone did not resolve the fallback. Investigate the vendor calibration-read path rather than repeatedly retrying pairing.
- The native host supports explicit SSP numeric confirmation; it never automatically accepts unknown devices. This is not yet a finished pairing UI.

Current runtime remains a temporary independent Debian boot; the normal stock recovery route is preserved. Component work is incomplete. Live process IDs are intentionally not treated as durable configuration.
