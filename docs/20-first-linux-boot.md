# Shortest path to the first Linux boot

Target: Lenovo Tab M7 Wi-Fi TB-7305F, machine type `ZA550172IN`, MT8321/MT6580, 1 GB RAM, 16 GB eMMC, Android 9, `TB-7305F_S100093_221227_ROW`, ARMv7 hard-float. Audit and laptop verification: 30 November 2026. The real tablet stayed disconnected.

## Fork versus upstream

The local branch `dev/m0-m1-baseline`, the fork's public `main`, and upstream's public `main` all resolve to `b785c577c35a80768d97ca2aaf7f333c49b82d19`. There is no tracked difference from that upstream revision. The working tree contains the local benchmark, graphics, rootfs, shell, test and report additions. They are untracked and are part of this project state. The fork's `upstream` remote is configured with `no_push`. [Upstream revision](https://github.com/brtwrs/lenovo-m7-linux/tree/b785c577c35a80768d97ca2aaf7f333c49b82d19) · [Fork](https://github.com/Arman-Khan-24/lenovo-m7-linux-OS)

| Area | Already present | Remaining for first boot |
| --- | --- | --- |
| Android kernel and hardware | Lenovo 4.9 kernel, init and vendor stack. Upstream keeps Android and starts Debian in a chroot. Local stock evidence covers Mali, framebuffer, Binder, HIDL composer 2.1, allocator/mapper 2.0, touch/key names and the MTK Wi-Fi chain. | Verify HWC registration and ownership after stopping SurfaceFlinger. Confirm actual touchscreen and key event-node numbers, then test rotation and touch delivery. [Hardware evidence](16-firmware-compatibility.md) |
| Root and boot | Upstream Magisk module, one-shot Linux marker, persistent mode and Android override already exist unchanged. The host-tested mode selector consumes the one-shot marker before dispatching. | Exact-unit unlock eligibility, original recovery image and validated recovery-mode root remain unresolved. A module-only test does not validate any of them. [Boot module](04-boot-module.md) |
| Debian userspace | Upstream Debian 12 ARMHF package list reproduced with the fork's snapshot-pinned Arch builder. Includes OpenSSH, WPA supplicant, DHCP and iproute2. | Stage the required chroot mount points, provision a unique SSH host key and private test-network configuration, and validate extraction and startup paths. [Rootfs instructions](03-debian-rootfs.md) |
| EGL and compositor | All three upstream patches are present. Local pinned builds produced libhybris, Droidian wlroots `libwlroots.so.7d`, and Cage 0.1.3. | Combine ARMHF runtime packages with the tested binaries, Halium 9 Bionic/HWC compatibility files and environment script. Then exercise Android Mali/EGL and HWC on the tablet. [Graphics builds](19-graphics-and-multiwindow.md) |
| UI and optional services | Upstream Qt launcher and demo are present. The fork's Qt shell and patched Sway were tested separately on the laptop with software rendering. Wi-Fi, audio, camera and hardware-service implementations are already in the upstream tree. | Stage one simple Qt Quick client using upstream Cage. Add desktop shell features and Sway after the reference path works. Add audio separately when testing the functional RAM profile. [App setup](09-apps.md) · [Audio](13-audio.md) · [Hardware services](14-hardware-services.md) |
| Recovery and benchmarks | A stock memory baseline, Linux collector and firmware/recovery audit exist. No proven exact stock recovery path. | Keep recovery work parallel to laptop engineering. Real installation requires explicit authorization, and the operator needs the current recovery limitations for that decision. [Recovery audit](recovery-gate.md) · [Memory protocol](17-idle-memory.md) |

Installation audit covered the README and upstream chapters [1](01-overview.md), [2](02-unlock-and-root.md), [3](03-debian-rootfs.md), [4](04-boot-module.md), [5](05-wifi.md), [6](06-framebuffer-and-touch.md), [7](07-gpu-libhybris.md), [8](08-compositor.md), [9](09-apps.md), [10](10-hardware.md) and [11](11-recovery-and-pitfalls.md). Chapters [12](12-camera.md), [13](13-audio.md) and [14](14-hardware-services.md) describe services outside the first display test. The fork contains their source, build scripts, configuration examples and licenses.

## Exact-device prerequisites

1. **Authorized bootloader unlock.** Recorded stock state is locked with green AVB and enforcing verity. Upstream reports OEM unlocking disabled on its tablet and uses a protected-partition modification. That behavior and firmware equivalence have not been established for this unit. Check the exact unit's OEM unlock eligibility and supported authorization procedure before a future unlock decision. An authorized state change normally wipes user data. Authorization to experiment does not itself enable the bootloader. [Android bootloader states](https://source.android.com/docs/security/features/verifiedboot/device-state)
2. **Original image and correct Magisk path.** Upstream reports Magisk 31.1, ARMv7, in recovery on legacy system-as-root. Our stock system reports `ro.build.system_root_image=true`, no slot suffix, and separate `boot` and `recovery`. These are consistent hints. An original exact-unit or verified exact-build recovery image is needed to inspect its header, ramdisk and signature/AVB coverage before deciding where to patch. Upstream names the shared Android ID `PPR1.180610.011`, which leaves the full Lenovo build and image equivalence open. [Upstream root assumptions](02-unlock-and-root.md) · [Magisk installation](https://topjohnwu.github.io/Magisk/install.html)
3. **Recovery entry and root on demand.** The first experiment should use a separately validated manual recovery-mode entry, if supported, and confirm Magisk root and shell authorization with the Linux module still inactive. Stock `para` maps to `/misc`. Upstream's optional `para` setup makes recovery boot persistent. The stock rebuild patch is present and its exact trigger has yet to be verified. A rooted Android session and a clean stock start are distinct checks. [Recovery details](recovery-gate.md)
4. **HWC and input.** Stock confirms the named vendor services and kernel nodes. The first GPU session still needs the actual composer, allocator, mapper, gralloc, Mali and Binder stack to initialize after the Android UI is stopped. Upstream's input mapping assumes `event1` and `event2`. Use observed input names and IDs on this unit before reusing those numbers. Stock display timing was about 42.8 Hz. Keep the first Qt scene simple and use native 600×1024 or the proven 1024×600 rotation. [Device evidence](16-firmware-compatibility.md)

## Minimum integration gaps found on Arch

- **Chroot layout.** The local baseline archive deliberately excludes `./dev`, `./proc` and `./sys`. The laptop runner creates its own temporary `dev` and `proc`. Create `/data/linux/{dev,proc,sys,run,tmp,vendor,system}` in deployment staging and ensure that devpts exists after binding Android's `/dev`. Keep the current mount logic for the first reference test. The ARMHF guest confirmed `wpa_cli`, `sshd` and `/etc/udhcpc/default.script` exist.
- **Runtime bundle.** An offline merge of the cached Debian desktop and graphics archives resolved the Debian dependencies of `test_egl_configs`. Cage reported missing `libseat.so.1` (Debian ARMHF package `libseat1`). The merged archives also lacked `/opt/hybris/env.sh`, the Halium Bionic/HWC runtime libraries under `/opt/hybris/android/lib`, and the ARMHF Qt launcher and startup files under `/root/qml`. Add these through a staged assembly and rerun dependency checks in that assembled root. The upstream launcher build and Qt startup script already exist, including the original patches and license notices. [Halium extraction and placement](07-gpu-libhybris.md) · [Qt startup](../scripts/qt-start.sh)
- **SSH setup.** The reproducible build strips generated host keys. Generating fresh keys and running `sshd -t` passed in an isolated guest. Provision unique keys and authorized access for the real installation. Use a trusted test network for the first Wi-Fi run and keep any credentials outside Git.
- **Boot signal.** The unchanged upstream script clears `linux-attempt` when its SSH command returns and before starting Qt. It can do this after an SSH failure. Treat initial display, usable input and explicit confirmation of the next Android boot as separate success checks. An Android-init or AVB failure occurs before the mode selector or its watchdog can help. [Boot script](../magisk-module/m7linux/linux-boot.sh)

## Eventual installation order

This sequence describes future work. Tablet connection, mode changes, unlock and writes are outside the current authorization.

1. On Arch, finish the runtime bundle and validate its hash manifest, file permissions, chroot paths and ARMHF linker resolution. Stage the unmodified module under `/data/adb/modules/m7linux` in the installation layout, with the shell hooks executable. Stage the Qt client and `qml-start.sh` under `/data/linux/root/qml` and the project scripts under `/data/linux/root/m7-linux`.
2. After separate authorization, recheck stock identifiers, unlock eligibility, supported boot/recovery entry and original recovery evidence. Export personal data before an approved unlock. The current recovery audit has no tested route to restore a failed locked unit when Android and fastboot are both unavailable. A failed unlock or flash can leave the device unbootable. [Recovery gate](recovery-gate.md)
3. Where a supported unlock and validated recovery image are available, establish the approved recovery-mode Magisk path. Verify Android starts and the shell can gain root with the Linux module disabled. Test the intended return path. Leave persistent recovery routing and persistent Linux mode out of the first trial.
4. Extract the staged Debian filesystem into `/data/linux` with ownership and modes preserved. Confirm chroot tools, private test-network credentials and SSH readiness with Android still running. Install the module and verify its default Android branch without activation markers.
5. Stage `/root/autostart-gpu` and `/root/autostart-qml` inside Debian. Set only the module's one-shot Linux marker `/data/adb/m7linux/linux-mode`. Use the validated recovery-mode entry. Check the boot log, absence of the Android UI processes, live HWC, libhybris EGL on Mali, one rendered Cage/Qt surface, calibrated touch, Wi-Fi and debug access. Compare hardware behavior with the stock evidence before expanding service scope.
6. Confirm the next boot reaches Android as expected and that the one-shot marker was consumed. Treat loss of root or automatic recovery regeneration as observations to reconcile with the validated device path. Only after a repeatable reference boot, test the existing Sway candidate and custom shell in a separate run.

## RAM and responsiveness

- The tablet exposes **953.1 MiB**. The hard ceiling is **150 MiB total idle**, with **under 100 MiB** as the goal. The separate headroom target is **800–850 MiB available to apps**. If total idle residency were 100–150 MiB, the arithmetic remainder on the OS-visible pool would be about 803–853 MiB. Actual `MemAvailable` needs its own measurement.
- Stock Android Home medians for available headroom were **369.6, 393.1 and 382.8 MiB** across the three cold boots. Android's kernel subtotal medians were **187.6–193.7 MiB** under that stock workload. They do not identify the retained kernel/vendor floor after the Linux handoff. The upstream free-RAM anecdote has no documented accounting method. Laptop PSS and storage savings are not tablet memory results. **150 MiB is ambitious. Under 100 MiB remains a stretch goal until the target is measured.**
- Start with Android init, kernel, Binder/HWC, Wi-Fi and thermal/power services plus Cage and one Qt client. Leave browser, camera, MQTT, Bluetooth proxy and other optional daemons out of the initial profile. Keep SSH for diagnosis and account for it. Add required audio separately and report when the measured workload does not cover the full usable desktop.
- After hardware validation, use the existing collector from the Lenovo system PID namespace. Measure vendor-only, core, compositor, shell and then full usable idle. Run three cold boots with five samples each at comparable settled home-screen conditions. Report PSS, kernel-resident allocations, GPU/CMA/ION buffers and zRAM with overlap and missing data identified. Publish `MemAvailable` separately, carry unknown allocations through the lower bound, and compare against the stock series. [Benchmark protocol and stock values](17-idle-memory.md)

## Verification scope

The Debian ARMHF build and host smoke tests run under Cortex-A7 QEMU in private namespaces. The boot-module test ran the original `post-fs-data.sh` with a stub child under the same isolation. Normal Android, one-shot Linux and next Android, persistent mode with retry fallback, and the Android override all passed. Both original hooks passed shell syntax checks. The actual Android boot payload, hardware calls and Magisk lifecycle need target-device evidence.

| Local result | Evidence |
| --- | --- |
| Fresh Debian 12.15 ARMHF baseline | Built with the repository's `rootfs/build-local.sh baseline` and verified with `rootfs/smoke-local.sh baseline`. The 132-package image is 82,636,800 bytes. Archive SHA-256 `9a8b2f19266c3c166b21c2faca30149477edeed382c649b8360ded1cf963c5a9`. Archive and manifest passed their checksum file. No generated SSH host keys were included. |
| Module staging | The host tar preserves byte-identical upstream scripts staged at mode `0755` and metadata at `0644`. SHA-256 `0d47f8799a394196e0f33dfb3a065b4d767e42ed3f6db908ec2ebaf8836eb47f`. It is a staging tar for the documented layout. |
| Desktop regression | The existing ARMHF desktop archive passed the headless Weston smoke test again. Qt rendered a 1024×600 Wayland buffer. Two clients and an xdg-popup passed. Weston printed drag-and-drop cursor warnings during the test. |
| Combined runtime check | The cached Debian desktop and graphics build outputs were unpacked together in a private guest. The missing Cage dependency and runtime files are listed above. Tablet EGL and HWC were never invoked. |

Artifacts, inputs and logs are outside Git under `~/.cache/m7-dev/first-boot.UNQjbw3x/`. This work added only this report to the project. No device commands were run.

## 30 November 2026 follow-up · Touch and combined runtime

The branch, fork and upstream HEAD matched `b785c577c35a80768d97ca2aaf7f333c49b82d19` when rechecked. This follow-up used read-only ADB diagnostics and isolated laptop builds. No tablet boot state, partitions, permissions or calibration were changed.

### Touchscreen and keys

ADB saw exactly one tablet. Model `Lenovo TB-7305F` and fingerprint `Lenovo/LenovoTB-7305F/7305F:9/PPR1.180610.011/S100093_221227_ROW:user/release-keys` matched. Android reports a physical 600×1024 panel at 160 dpi. Its input mapper reports a landscape 1024×600 viewport, orientation 1, with an identity affine calibration and the normal orientation-aware transform. The axis geometry is consistent with a portrait sensor and a rotated Android viewport.

| Input | Node | Observed capabilities |
| --- | --- | --- |
| `mtk-tpd` | `/dev/input/event2` | Direct touchscreen. `ABS_MT_POSITION_X` 0–600, `ABS_MT_POSITION_Y` 0–1024, both resolution 0. `ABS_X` 0–600 (resolution 600), `ABS_Y` 0–1024 (resolution 1024), `ABS_MT_TRACKING_ID` 0–10, `BTN_TOUCH`. |
| `mtk-kpd` | `/dev/input/event1` | Advertises Volume Up, Volume Down and Power. Raw physical key delivery unconfirmed. |
| `ACCDET` | `/dev/input/event0` | Headset keys also advertise volume codes. Use `mtk-kpd` for the Escape-key test. |

| Test position | Raw X | Raw Y | Events detected | Notes |
| --- | ---: | ---: | --- | --- |
| Top-left | — | — | Unmeasured | No confirmed physical tap |
| Top-centre | — | — | Unmeasured | No confirmed physical tap |
| Top-right | — | — | Unmeasured | No confirmed physical tap |
| Centre-left | — | — | Unmeasured | No confirmed physical tap |
| Centre | — | — | Unmeasured | No confirmed physical tap |
| Centre-right | — | — | Unmeasured | No confirmed physical tap |
| Bottom-left | — | — | Unmeasured | No confirmed physical tap |
| Bottom-centre | — | — | Unmeasured | No confirmed physical tap |
| Bottom-right | — | — | Unmeasured | No confirmed physical tap |

**Inconclusive.** Both node-specific read commands ran to the 105-second timeout, exit 124, with zero output and no reported permission errors. The operator did not confirm physical gestures. Device enumeration and plausible axes confirm the kernel registered an input device, leaving digitizer, driver and Android dispatch behavior open. Axis/rotation mismatch is unsupported by the inventory alone. Read-only driver checks also returned `Permission denied` for the input sysfs name files and `dmesg: klogctl: Permission denied`, leaving controller-specific kernel diagnostics unavailable. Volume Up detection by the upstream escape code is also untested. Raw logs and inventory remain outside Git at `~/.cache/m7-dev/runtime-touch.8I7kP2j9/`.

To repeat, first verify that exactly one authorized `Lenovo TB-7305F` is present and re-identify the nodes with `adb shell getevent -lp`. With the paths above confirmed, run the following from a private directory outside Git. With the screen awake, tap the nine positions in table order with about two seconds between taps, then briefly press Volume Up, Volume Down and Power last. If only some taps produce events, capture each position in its own window to associate missing events with the intended position.

```sh
umask 077
timeout 105 adb shell -tt getevent -lt /dev/input/event2 > touch-raw.txt 2>&1 &
timeout 105 adb shell -tt getevent -lt /dev/input/event1 > keys-raw.txt 2>&1 &
wait
```

### Magisk v31.1 and the one-shot path

| Question | Evidence and limit |
| --- | --- |
| What runs after a recovery entry? | M7 upstream reports that booting its patched recovery enters Android with Magisk and `ro.bootmode=recovery`. This differs from the recovery menu. Magisk's general recovery documentation distinguishes those paths. The key sequence and actual mode on this firmware still need observation. [M7 instructions](02-unlock-and-root.md) · [Magisk v31.1 installation](https://github.com/topjohnwu/Magisk/blob/v31.1/docs/install.md#magisk-in-recovery) |
| Does the hook run? | Magisk v31.1 adds an Android init `on post-fs-data` action and calls module handling after environment and safe-mode checks. Enabled modules can run their early script in Android's boot. A device sitting at the recovery menu supplies no proof that this trigger ran. The host only exercised the selector with a stub child. [Magisk init hook](https://github.com/topjohnwu/Magisk/blob/v31.1/native/src/init/rootdir.rs) · [Magisk boot stages](https://github.com/topjohnwu/Magisk/blob/v31.1/native/src/core/bootstages.rs) · [Module dispatch](https://github.com/topjohnwu/Magisk/blob/v31.1/native/src/core/module.rs) |
| Are the one-shot marker and next normal boot distinct? | The hook removes `linux-mode` before it launches `linux-boot.sh` and creates `linux-attempt`. The host verified consumption and the flag-free Android branch. A normal reboot with unchanged `para` is expected to take the stock Android boot path if Android's boot image remains intact and the loader has no recovery request pending. Return to Android and possible stock recovery regeneration remain untested on this unit. [Selector source](../magisk-module/m7linux/post-fs-data.sh) · [Para generator](../scripts/make-para.py) |
| Will the watchdog recover any failed first display? | The 300-second watchdog requests reboot only while `linux-attempt` exists and `linux-stay` is absent. In the one-shot case, the marker was already consumed, so a subsequent hook without `linux-vast` skips Linux. The concrete gap is line 42 of `linux-boot.sh`: it removes `linux-attempt` regardless of the SSH exit code and before starting Qt. SSH or display failure can therefore leave the watchdog disabled. A future small fix should clear the marker only when the chosen success condition is verified. The upstream module was unchanged. [Boot payload](../magisk-module/m7linux/linux-boot.sh) |
| Does Volume Up escape work? | The script listens for labeled `KEY_VOLUMEUP DOWN` through `getevent -lq` during the first 20 seconds. The key capability was verified on `mtk-kpd`. The physical event and the Linux-mode escape remain untested. |
| Is the boot-loop key valid? | The v31.1 source maps `BootloopCount` to `bootloop`, increments it early, and resets it on boot-complete. The module targets that key and v31.1 documents `magisk --sqlite SQL`. Its runtime effect and ordering on the tablet remain untested, and its current log line follows the SQL call regardless of return status. [Magisk database](https://github.com/topjohnwu/Magisk/blob/v31.1/native/src/core/db.rs) · [Magisk tools](https://github.com/topjohnwu/Magisk/blob/v31.1/docs/tools.md) · [Magisk boot stages](https://github.com/topjohnwu/Magisk/blob/v31.1/native/src/core/bootstages.rs) |

### Combined Debian, Halium, Cage and Qt runtime

The completed archive is `/home/aakaa/.cache/m7-dev/runtime-touch.8I7kP2j9/debian-armhf-halium-cage-qt.tar`, **331,632,640 bytes**. SHA-256 `0696e7f5c3dc898c897488c70eded36df89e6e2f6de299c70c7028cc0cf689ef`. The same directory contains `SHA256SUMS`, `COMPONENTS.tsv` with exact component sizes and SHA-256, `final-packages.tsv`, and `combined-validation.log`.

- The first build established the 231-package runtime manifest and compiled the upstream launcher. Its packaging step failed because the isolated build root lacked `/dev/fd`. The retry used the existing Debian desktop archive as a persistent build workspace, added the expected `/dev/fd` link, built the same launcher and removed the temporary build packages and desktop-test extras. The final manifest exactly matched the planned runtime and retained all 132 baseline packages at their original versions and architectures.
- The archive contains the existing patched libhybris, Droidian wlroots and Cage 0.1.3 builds, `libseat1:armhf` 0.7.0-6, the upstream Hybris environment, and the original ARMHF Qt launcher, QML demo and startup script. The Qt launcher was rebuilt because the cached launcher was x86-64. The software-rendering dependencies support the Arch test. The production startup script still selects hwcomposer and Wayland EGL.
- The four Android runtime libraries were extracted from the upstream LuneOS Halium 9 mako sparse system image using the repository's sparse converter and read-only `debugfs`. The 71,018,590-byte release asset passed the bzip2 test and matched the release asset length. Its local SHA-256 is `9f258461ba71306231400a45fce45539800ad8823e4d50f7c5f9f17d4427d467`. The release metadata exposed no published digest. These four Bionic libraries use the Android ARMv7 soft-float calling convention. The Debian ARMHF caller side uses hard-float through libhybris. The remaining Android-side dependencies use the tablet's `/vendor` and `/system` paths. [Pinned Halium release](https://github.com/webOS-ports/halium-images/releases/tag/halium-luneos-9.0-20240313-1-mako.tar.bz2)
- In a fresh extraction, the isolated Cortex-A7 guest verified the full mount-point layout, modes `1777` for `/tmp` and `0755` for `/run`, root ownership, executable Qt/startup files and shared-library symlinks. The archive-wide ELF scan found 1,075 Debian/graphics objects and four Bionic objects, all ELF32 ARM. `file` and `readelf` confirmed ARMv7 hard-float for the main Debian executables and the separate ABI for the Halium objects.
- `ldd` resolved all tested Debian-side libraries for Cage, wlroots, libhybris EGL/GLES/HWC, the Qt launcher and the Wayland EGL platform plugin. `libseat.so.1` resolved in both Cage and wlroots. The actual Android HWC/Binder dynamic loads remain tablet tests.
- `sshd -t -p 2222` passed and the isolated guest listened on loopback port 2222 using a fresh disposable Ed25519 host key. The archive excludes SSH host keys. At an authorized first setup, generate unique host keys in the installed Debian chroot before the module starts SSH and provision the operator's public key in `/root/.ssh/authorized_keys`. Keep that file, private keys and WPA credentials outside Git. WPA supplicant, DHCP and iproute2 are present. Wi-Fi association remains a device test.
- Cage launched the original Qt demo under headless Mesa software rendering. The trace showed xdg-toplevel creation, a submitted Wayland buffer and a compositor callback for a requested frame. The first harness returned 137 while tearing down its timed run after the app was already rendering. The corrected harness exits after observing the frame. The pinned wlroots headless backend continued logging output-damage messages. This test establishes userspace integration and frame protocol behavior. Mali acceleration, Android HWC presentation, physical input and tablet performance are still untested.

- The optional two-client/popup regression did not cleanly pass. The first run timed out after the second client requested a toplevel. The static-first-client retry recorded two client buffers and an xdg-popup lifetime, then hit a Wayland termination assertion during the bounded run. The reference single-client Cage/Qt test passed on both corrected runs. The upstream compositor and boot module were kept unchanged.

**Next shortest steps.** Repeat the raw touch and key capture with physical gestures when available. Before any separately authorized Linux boot, establish exact-unit unlock eligibility, a trusted recovery image, and a validated entry that reaches Android with Magisk while `para` remains untouched. Verify a normal Android return and the real Volume Up key independently. Then try the prepared one-shot Cage/Qt reference display path. The exact stock recovery route is still unverified. No device RAM result has been measured from this bundle.

## 30 November 2026 follow-up · Readback preparation and first-display fallback

### Input check

One authorized Lenovo TB-7305F with fingerprint `Lenovo/LenovoTB-7305F/7305F:9/PPR1.180610.011/S100093_221227_ROW:user/release-keys` was present. A fresh `getevent -lp` matched `mtk-tpd` to `/dev/input/event2` and `mtk-kpd` to `/dev/input/event1`. It confirmed multitouch X 0–600 and Y 0–1024, both with reported resolution 0, tracking IDs 0–10, and `BTN_TOUCH`. The keypad reports Volume Up, Volume Down and Power capabilities. The operator asked to skip the physical test, so both live reads were cancelled by the host. The separate raw logs were empty, and each process returned 143. Physical touch and key response remain unmeasured.

The reusable input script is `~/.cache/m7-dev/input-tools.WK0EFAsk/capture-input.sh`. It requires one matching ADB target, discovers both nodes and opens independent 105-second captures, prints the test sequence and creates private per-run logs. The cancelled run is retained under `~/.cache/m7-dev/input-capture.bY1Vt2Vv/`.

### Exact-unit backup preparation

No installed or independently available local MTKClient was found in the inspected tool paths or package metadata. The source-only review used public revision `f591dcffa90684ea6e6973c373dd06a8a0a5c640`, which declares version 2.1.4. MTKClient was never run. The reference M7 documents the bulk reader `rl` with a skip list. In the pinned revision, `r` maps named partitions to explicit output filenames and `rl` normally creates `<partition>.bin`. They dispatch to storage reads, while write/erase commands act on the device's flash. The connection and download-agent setup runs before dispatch and can enter security-bypass logic. The `--stock` flag alone does not guarantee a non-bypass route across branches. Also, `rl` can fall back to a full flash read if GPT discovery fails and writes identical acquired GPT data into both its GPT-named outputs. Those two files do not establish independent primary and backup table reads. An exact, approved readback invocation for this locked unit is **blocked** pending a verified authorized transport and loader. [M7 upstream instructions](02-unlock-and-root.md) · [MTKClient command and reader source](https://github.com/bkerler/mtkclient/blob/f591dcffa90684ea6e6973c373dd06a8a0a5c640/mtkclient/Library/DA/mtk_da_handler.py) · [Legacy DA source](https://github.com/bkerler/mtkclient/blob/f591dcffa90684ea6e6973c373dd06a8a0a5c640/mtkclient/Library/DA/legacy/dalegacy_lib.py)

| Linux block node | Future backup filename | Expected bytes |
| --- | --- | --- |
| `/dev/block/mmcblk0p6` | `lk.bin` | Independently verified GPT size pending |
| `/dev/block/mmcblk0p7` | `boot.bin` | Same |
| `/dev/block/mmcblk0p8` | `recovery.bin` | Same |
| `/dev/block/mmcblk0p9` | `para.bin` | Same. Entire partition, including data outside the bootloader message. |
| `/dev/block/mmcblk0p11` | `dtbo.bin` | Same |
| `/dev/block/mmcblk0p12` | `vbmeta.bin` | Same |
| `/dev/block/mmcblk0p15` | `frp.bin` | Same. Use only an authorized preservation route for this protected partition. |
| `/dev/block/mmcblk0p16`, `p17` | `tee1.bin`, `tee2.bin` | Same, separately per entry |

The node mappings come from the prior stock ADB audit. The exact GPT geometry and partition sizes remain unavailable. An authorized acquisition should record device logical sector size, independently validated primary and secondary GPT data, LBA ranges and partition sizes. Calculate each user-area image's expected bytes from its validated sector count and logical sector size. Both eMMC boot regions, `/dev/block/mmcblk0boot0` and `/dev/block/mmcblk0boot1`, require separate geometry and readback verification if preloader recovery is in scope. Add other proven boot-chain dependencies and supported same-unit calibration backups as needed. Exclude `userdata`, `system`, `vendor`, `cache` and optional large regions from this small named readback, with full restoration coverage tracked separately. [Partition inventory and backup scope](recovery-gate.md)

For a later operator-initiated authorized session, create a fresh private directory for each independent read. Keep the tool, exact version, device identity, transport and geometry with the images. Never substitute an inferred file length for an expected length. The host-only verifier `~/.cache/m7-dev/input-tools.WK0EFAsk/verify-readback.py` accepts a tab-separated `filename.bin<TAB>expected_bytes` inventory with no header. It checks the named image sizes and prints SHA-256 lines suitable for checksum verification. Synthetic files passed SHA-256 verification. The verifier rejected a truncated file and a symlink. These tests exercised only host files. For an actual backup, compare independently read images and store a second verified encrypted copy.

### Offline recovery-image checks

No same-unit original recovery image was found in the inspected locations. Recovery-image applicability is unverified. After acquiring a trusted image, keep the full raw partition unchanged and inspect a separate copy:

1. Record source provenance, original partition byte count and SHA-256. Compare the independent readbacks and preserve padding or trailers in the untouched original.
2. Inspect magic, header version, page size, component lengths and bounds with a trusted offline Android boot-image unpacker. Account for any MediaTek wrapper, recovery DTBO and data after the parsed image. Extract only into a private scratch directory.
3. Identify the ramdisk compression and archive structure. Verify whether it contains the expected init and recovery assets. Check the firmware's legacy system-as-root assumptions against the exact boot and recovery images and the recorded stock properties.
4. Inspect AVB footer/VBMeta metadata and signature or vendor trailer indicators. Compare available chain descriptors and trusted signing evidence against stock. A missing AVB footer alone leaves verification behavior unresolved.
5. Compare the observed image layout, recovery ramdisk and boot flow to the v31.1 ARMv7 requirements. Treat supported root and recovery entry on this exact unit as a later device check. This review stops at inspection. [Android boot-image headers](https://source.android.com/docs/core/architecture/bootloader/boot-image-header) · [AOSP AVB](https://android.googlesource.com/platform/external/avb/+/refs/heads/main/README.md) · [Magisk v31.1 installation](https://github.com/topjohnwu/Magisk/blob/v31.1/docs/install.md)

### Smallest first-boot fallback proposal

For the initial one-shot reference display trial, leave `linux-attempt` armed for the whole existing 300-second window. In a future first-trial staging copy, remove the unconditional clear after SSH and leave the Magisk boot-loop counter intact during the trial. Keep `linux-vast` and `linux-stay` unset. Keep the existing one-shot marker consumption and Android override, and leave `para` untouched. If the watchdog starts and Android accepts its reboot request, the next normal boot can take the Android path even after a successful display trial. Failures before the watchdog starts, or hangs that stop it running, remain outside its coverage. No module files changed in this follow-up. [Watchdog, SSH and launch source](../magisk-module/m7linux/linux-boot.sh) · [One-shot selector](../magisk-module/m7linux/post-fs-data.sh)

| Checkpoint | What counts as evidence |
| --- | --- |
| SSH startup | Successful command result, listener and ideally an authenticated connection. Record SSH errors independently. |
| Qt startup | Cage and the Qt client initialize and the intended QML loads. The current background-launch log only confirms a launch request. |
| First rendered frame | A frame from the exact reference client reaches the compositor, with target HWC presentation evidence when available. Keep this checkpoint separate from process startup. |
| User-confirmed display | A person sees the expected Qt reference screen on the tablet. Record confirmation without clearing the first trial's return timer. |

The shortest remaining route is an authorized exact-unit readback, offline recovery validation, then separately authorized validation of Android-with-Magisk entry and normal Android return. The prepared one-shot Cage/Qt test follows those checks. No BROM session, partition reads, writes, mode change or recovery patching was performed. The runtime archive and prior logs were preserved.


## 30 November 2026 follow-up · Read-only bootloader capability audit

Arch host used Android Debug Bridge 1.0.41 and Fastboot, both Platform Tools `37.0.1-15733141`. The fork remained on `dev/m0-m1-baseline` at `b785c57`. The exact serial was recorded in the private audit directory and used for every device command. A single authorized USB TB-7305F matched the expected firmware fingerprint throughout. Only the two authorized reboots and read-only queries were performed.

| Android property | Before reboot | Settled Android return |
| --- | --- | --- |
| `ro.product.model` | `Lenovo TB-7305F` | `Lenovo TB-7305F` |
| `ro.product.device` | `7305F` | `7305F` |
| `ro.build.fingerprint` | `Lenovo/LenovoTB-7305F/7305F:9/PPR1.180610.011/S100093_221227_ROW:user/release-keys` | `Lenovo/LenovoTB-7305F/7305F:9/PPR1.180610.011/S100093_221227_ROW:user/release-keys` |
| `ro.build.version.release` | `9` | `9` |
| `ro.build.version.incremental` | `TB-7305F_S100093_221227_ROW` | `TB-7305F_S100093_221227_ROW` |
| `ro.bootmode` | `normal` | `normal` |
| `sys.oem_unlock_allowed` | `1` | `1` |
| `ro.boot.flash.locked` | `1` | `1` |
| `ro.boot.verifiedbootstate` | `green` | `green` |
| `ro.boot.vbmeta.device_state` | `locked` | `locked` |
| `ro.build.system_root_image` | `true` | `true` |
| `ro.boot.slot_suffix` | `(empty)` | `(empty)` |
| `ro.boot.vbmeta.avb_version` | `1.1` | `1.1` |
| `ro.boot.vbmeta.digest` | `5751e873a6c948981fbfb8bd9eac35dffe95e7fb53e0f2e920271dd110725ba9` | `5751e873a6c948981fbfb8bd9eac35dffe95e7fb53e0f2e920271dd110725ba9` |
| `ro.boot.vbmeta.hash_alg` | `sha256` | `sha256` |
| `ro.boot.vbmeta.invalidate_on_error` | `yes` | `yes` |
| `ro.boot.vbmeta.size` | `6144` | `6144` |
| `ro.oem_unlock_supported` | `1` | `1` |
| `system.faceunlock.first.lock.screen` | `false` | — |
| `system.faceunlock.first.start.device` | `false` | — |
| `sys.boot_completed` | — | `1` |

An empty direct property response is shown as `(empty)`. A dash means the property was absent from that snapshot or was collected only after reboot. `sys.oem_unlock_allowed` was empty in the initial post-reboot check and returned to `1` after Android settled. It is Android’s reported allowance. `ro.oem_unlock_supported=1` describes platform support. `ro.boot.flash.locked=1`, VBMeta state `locked`, and Verified Boot `green` describe the locked verified boot. `ro.build.system_root_image=true` supports the legacy system-as-root assessment. An empty slot suffix and the previously observed unsuffixed partitions are consistent with A-only. These properties cannot establish the recovery ramdisk format or actual unlock acceptance.

ADB bootloader reboot exited 0. The first Fastboot enumeration was empty. The second showed exactly one Fastboot device and matched its serial to the verified tablet. The commands below were run with that explicit serial. Output includes local Fastboot completion lines and remote responses.

| Fastboot query | Exact response lines | Host exit | Support and interpretation |
| --- | --- | ---: | --- |
| `fastboot getvar product` | `product: mt8321_GO`<br>`Finished. Total time: 0.002s` | 0 | Supported. Board identifier `mt8321_GO`. |
| `fastboot getvar unlocked` | `unlocked: no`<br>`Finished. Total time: 0.002s` | 0 | Supported. Currently locked. |
| `fastboot flashing get_unlock_ability` | `(bootloader) unlock_ability = 16777216`<br>`OKAY [  0.005s]`<br>`Finished. Total time: 0.005s` | 0 | Supported. Noncanonical decimal `16777216` (`0x01000000`). Eligibility remains unresolved. |
| `fastboot getvar secure` | `secure: yes`<br>`Finished. Total time: 0.002s` | 0 | Supported. The bootloader reports secure. |
| `fastboot getvar is-userspace` | `getvar:is-userspace                                FAILED (remote: 'GetVar Variable Not found')`<br>`Finished. Total time: 0.002s` | 0 | Unsupported. Remote failure despite host exit 0. This result supplies no userspace-mode value. |

Normal return **passed**. Fastboot acknowledged reboot with `Rebooting                                          OKAY [  0.002s]` and host exit 0. The same serial returned on ADB. `ro.bootmode=normal` and `sys.boot_completed=1` were observed, and the settled window dump showed the Lenovo launcher activity while the status bar held focus. Physical screen visibility and lockscreen interaction were not checked. Model, exact firmware fingerprint, verified-boot state and lock state matched the pre-reboot readings.

AOSP documents `1` for `get_unlock_ability`. The implemented Fastboot query returned a different value on this unit. The Android `1` and the Fastboot response therefore leave standard unlock eligibility **unresolved**. The upstream guide reports a standard unlock refusal on its reference tablet before an FRP change. Its reported build is the generic Android build ID. The present audit establishes neither that the reference workaround is required here nor that standard unlocking would be accepted. There was no unlock attempt and no FRP access. [AOSP bootloader state guidance](https://source.android.com/docs/core/architecture/bootloader/locking_unlocking) · [Upstream unlock and recovery notes](02-unlock-and-root.md) · [Upstream boot module](04-boot-module.md)

Next, establish an authorized unlock route for the exact unit and obtain a trusted original recovery image for offline ramdisk, header and signature checks. Stock recovery availability for this exact build remains unverified. If later authorized, validate Android-with-Magisk entry and normal Android return before the existing one-shot Cage/Qt display trial. The recovery strategy and runtime archive remain unchanged.

Raw output, errors, exact commands, exit codes and device serial are retained outside Git in `~/.cache/m7-dev/bootloader-audit.8FvDqn16/`. The report omits the serial.

## 30 November 2026 follow-up · FRP flag encoding

**Strong evidence the FRP OEM-unlock flag is already enabled.** The observed Android property and the Fastboot word agree under the read conventions found in public MediaTek LK and Android 9 reference source. Changing FRP merely to enable that flag is likely unnecessary. Actual unlock acceptance on Lenovo's exact LK remains unresolved.

### Numerical explanation and public source

If the last four FRP bytes are `00 00 00 01`, a 32-bit little-endian load places the final `01` in bits 24–31. The result is `1 × 256³ = 16,777,216 = 0x01000000`. A single-byte read of that same final byte returns `1`. The four-byte pattern is inferred from the reported value under the LK read model. No device bytes were read during this audit.

| Source | Verified read-side behavior | Scope |
| --- | --- | --- |
| Android 9 AOSP persistent-data service | Reads the last byte of the persistent block and checks it for nonzero. Its startup code publishes `sys.oem_unlock_allowed` as `1` or `0`. | Reference Android behavior. Lenovo's exact service implementation was not independently verified. [AOSP Android 9 source](https://android.googlesource.com/platform/frameworks/base/+/android-9.0.0_r61/services/core/java/com/android/server/PersistentDataBlockService.java) |
| Public MT6580 LK for Tele2 Midi 1.1 | `fastboot_get_unlock_perm()` reads `sizeof(unsigned int)` from `FRP size - sizeof(unsigned int)`. On this ARM32 implementation that is four bytes at size minus four. The unlock handler rejects zero with `if (!unlock_allowed)`. This file does not contain the decimal capability response handler. | Same SoC family, different device and build. [Pinned MT6580 source](https://github.com/Ultimate-1/lk_mt6580/blob/770b2cef4d264e41c81a44a163d41bbe0f09a387/app/mt_boot/sec_unlock.c) · [Board provenance](https://github.com/Ultimate-1/lk_mt6580/blob/770b2cef4d264e41c81a44a163d41bbe0f09a387/README.md) |
| Public MediaTek X20 and MT6765 LK | Both read the same four-byte field into an `unsigned int`. Both format the capability response as `unlock_ability = %d`, with no boolean normalization. Both unlock handlers check `!unlock_allowed`. Decimal output uses `%d`; for the observed positive value it prints `16777216` directly. | Corroborating MediaTek implementations. Neither is Lenovo's shipped binary. [Pinned X20 source](https://github.com/freedomtan/lk-x20-96-board/blob/16d26d50db8dae031cbbf0c4602dc037caf9281a/app/mt_boot/sec_unlock.c) · [Pinned MT6765 source](https://github.com/moto-penangf/lk-mt6765/blob/20ecf47387a0e88f8db1e774e9bd86ba0609c935/lk/app/mt_boot/sec_unlock.c) |

In these LK implementations, any nonzero word passes this particular gate. Other checks and device authorization can still affect the complete unlock operation. AOSP defines the capability as a normalized `1`; no exact-device evidence proves Lenovo normalizes or compares its raw word that way. [AOSP bootloader guidance](https://source.android.com/docs/core/architecture/bootloader/locking_unlocking)

### Lenovo evidence and the upstream helper

- **Verified on this unit:** `sys.oem_unlock_allowed=1` before reboot and after Android settled. It was blank while Android was starting. `ro.oem_unlock_supported=1`, `unlocked: no`, `secure: yes`, and green Verified Boot were recorded. The bootloader reported `unlock_ability = 16777216` on `TB-7305F_S100093_221227_ROW`. The property timing supplies no evidence of a persistent flag change. [Read-only audit above](#30-november-2026-follow-up--read-only-bootloader-capability-audit)
- **Verified in the upstream source:** The helper checks the input image's stored SHA-256 before producing an output image, changes the final-byte boolean flag to enabled, and recomputes the digest for the edited image. It does not prove the current byte value on our tablet. The reference guide reports an unlock refusal on its setup and identifies its firmware by the shared Android build ID `PPR1.180610.011`. The full Lenovo firmware identifier for that reference unit is unavailable. [FRP helper](../scripts/frp-unlock.py) · [Reference procedure](02-unlock-and-root.md) · [Upstream README](../README.md)
- **Verified mappings and unknown geometry:** Prior stock records map FRP to `/dev/block/mmcblk0p15` and LK to `/dev/block/mmcblk0p6`. The fstab mentions `lk2`, without an observed block alias. The audit found no trusted exact-unit FRP, LK or LK2 image or hash. Partition sizes and physical offsets remain unverified. The end-relative offsets in public source are code semantics for those implementations. [Stock partition evidence](recovery-gate.md)
- **Inference, strong confidence:** Android's enabled state and the exact nonzero LK word fit a terminal byte already equal to `1`. Leave FRP untouched. **Remaining uncertainty:** No provenance-matched Lenovo LK source or binary was available for comparison. Standard unlock acceptance and any additional exact-firmware checks remain unknown.

### Remaining prerequisites

1. Obtain a trusted original recovery image and an authorized exact-unit boot-critical backup. Verify partition geometry, lengths, provenance and hashes.
2. Inspect the original recovery and boot headers, ramdisk, any MediaTek wrapper, and AVB/signature coverage offline. Confirm Magisk v31.1 ARMv7 applicability to the actual boot path.
3. Establish the supported unlock route for this unit before any authorization to change device state. Stock Fastboot-to-Android return passed. Android-with-Magisk entry and Android return from that path remain untested.
4. Volume Up capability is present in prior input enumeration. Physical key delivery remains unmeasured because the physical test was skipped. Leave the touchscreen test skipped and treat the key escape as unverified.

The shortest safe path is authorized readback and offline image validation, followed by separately authorized verification of the exact Android-with-Magisk entry and normal return. Then use the staged one-shot Cage/Qt display trial with `para` untouched. This audit used host records and public source only.


## 30 November 2026 follow-up · Original recovery discovery and geometry

**Exact original recovery image remains unavailable.** No candidate was found in 31,255 enumerated host filenames, 23 readable archive indexes, one readable Chromium-family Downloads database, or the tablet shared-storage filename search. Host roots included Arch Downloads, the configured browser Downloads location `/media/d/downloads`, shared software storage, backups, project files and the M7 cache. One archive could not be indexed and one build-cache subdirectory denied traversal. Browser metadata was opened read-only from the saved database. The Windows system partition was unmounted, and the shared NTFS volume was read-only. The tablet search completed without errors. No new firmware download, tablet file transfer or recovery-image hash was made.

### Verified block aliases and geometry gaps

The single authorized USB TB-7305F matched `TB-7305F_S100093_221227_ROW`. The shell resolved 24 named block aliases. Android returned `Permission denied` for all 48 attempted start/count reads, five device-size or sector-size reads, and `/proc/partitions`. Representative errors were `cat: /sys/class/block/mmcblk0p8/start: Permission denied`, `cat: /sys/class/block/mmcblk0p8/size: Permission denied`, and `cat: /sys/class/block/mmcblk0/queue/logical_block_size: Permission denied`.

| Partition or region | Confirmed block node | Start sector | Sector count | Logical sector bytes | Expected image bytes |
| --- | --- | --- | --- | --- | --- |
| `proinfo` | `/dev/block/mmcblk0p1` | Unknown | Unknown | Unknown | Unknown |
| `nvram` | `/dev/block/mmcblk0p2` | Unknown | Unknown | Unknown | Unknown |
| `protect1` | `/dev/block/mmcblk0p3` | Unknown | Unknown | Unknown | Unknown |
| `protect2` | `/dev/block/mmcblk0p4` | Unknown | Unknown | Unknown | Unknown |
| `seccfg` | `/dev/block/mmcblk0p5` | Unknown | Unknown | Unknown | Unknown |
| `lk` | `/dev/block/mmcblk0p6` | Unknown | Unknown | Unknown | Unknown |
| `boot` | `/dev/block/mmcblk0p7` | Unknown | Unknown | Unknown | Unknown |
| `recovery` | `/dev/block/mmcblk0p8` | Unknown | Unknown | Unknown | Unknown |
| `para` | `/dev/block/mmcblk0p9` | Unknown | Unknown | Unknown | Unknown |
| `logo` | `/dev/block/mmcblk0p10` | Unknown | Unknown | Unknown | Unknown |
| `dtbo` | `/dev/block/mmcblk0p11` | Unknown | Unknown | Unknown | Unknown |
| `vbmeta` | `/dev/block/mmcblk0p12` | Unknown | Unknown | Unknown | Unknown |
| `vendor` | `/dev/block/mmcblk0p14` | Unknown | Unknown | Unknown | Unknown |
| `frp` | `/dev/block/mmcblk0p15` | Unknown | Unknown | Unknown | Unknown |
| `tee1` | `/dev/block/mmcblk0p16` | Unknown | Unknown | Unknown | Unknown |
| `tee2` | `/dev/block/mmcblk0p17` | Unknown | Unknown | Unknown | Unknown |
| `nvdata` | `/dev/block/mmcblk0p18` | Unknown | Unknown | Unknown | Unknown |
| `metadata` | `/dev/block/mmcblk0p19` | Unknown | Unknown | Unknown | Unknown |
| `oemkeystore` | `/dev/block/mmcblk0p20` | Unknown | Unknown | Unknown | Unknown |
| `secro` | `/dev/block/mmcblk0p21` | Unknown | Unknown | Unknown | Unknown |
| `keystore` | `/dev/block/mmcblk0p22` | Unknown | Unknown | Unknown | Unknown |
| `system` | `/dev/block/mmcblk0p23` | Unknown | Unknown | Unknown | Unknown |
| `preloader_a` | `/dev/block/mmcblk0boot0` | Separate eMMC region | Unknown | Unknown | Unknown |
| `preloader_b` | `/dev/block/mmcblk0boot1` | Separate eMMC region | Unknown | Unknown | Unknown |
| `lk2` | No alias observed | Unknown | Unknown | Unknown | Unknown |
| `odmdtbo` | No alias observed | Unknown | Unknown | Unknown | Unknown |

These results establish the names and nodes only. The `lk2` and `odmdtbo` entries remain fstab references. The preloader aliases designate separate eMMC hardware boot regions. Linux sysfs block `start` and `size` conventionally use 512-byte units, while GPT LBAs use the device logical sector size. Use the corresponding unit for any future byte-length calculation. No start, size, logical sector value or byte count was inferred from aliases or file lengths. [Earlier partition inventory](recovery-gate.md)

### Readback routes

| Method | Evidence and remaining limit |
| --- | --- |
| Stock Android ADB | Shared-storage filenames and block aliases are readable. Exact geometry access was denied. Earlier stock diagnostics also denied raw block access. ADB can retrieve an ordinary shared file when explicitly authorized and present. No candidate file was found. |
| Fastboot | The installed client advertises `fetch`; the previous session verified metadata queries on this bootloader, with a remote failure for `is-userspace`. AOSP documents Android 12 fastbootd vendor_boot fetching. This Android 9 tablet has no demonstrated fetch or raw read capability. No Fastboot command was sent to the device during this audit. [AOSP fastbootd](https://source.android.com/docs/core/architecture/bootloader/fastbootd) |
| MTKClient 2.1.4 | The pinned code routes user-area read requests through Download Agent initialization. Connection setup can trigger security-bypass behavior before the storage operation. The stock flag alone is insufficient to prove an authorized path across branches. Bulk read can fall back to full flash acquisition if GPT discovery fails. No MTKClient execution or BootROM session took place. [Pinned DA handler](https://github.com/bkerler/mtkclient/blob/f591dcffa90684ea6e6973c373dd06a8a0a5c640/mtkclient/Library/DA/mtk_da_handler.py) · [Pinned legacy DA path](https://github.com/bkerler/mtkclient/blob/f591dcffa90684ea6e6973c373dd06a8a0a5c640/mtkclient/Library/DA/legacy/dalegacy_lib.py) |
| Lenovo-authorized service and MediaTek transport | Request an exact-board, read-enabled OEM service route independent of RSA. The transport, trusted Download Agent, hardware-region selection and authentication must be confirmed for the locked MT8321. MediaTek documents signed USB download-agent concepts for Genio. That documents the mechanism, while exact Tab M7 support remains unknown. [MediaTek secure-boot documentation](https://genio.mediatek.com/doc/ubuntu/secure-boot.html) · [Lenovo Tab M7 support](https://pcsupport.lenovo.com/us/en/products/tablets/m-series-tablets/tab-m7/contactus) |

**No authorized exact-device partition readback route has been verified.** This session read shared filenames and kernel metadata only. It did not open any partition block device. Preserve FRP and the current lock state.

### Shortest path to first display

Request either a trusted exact-build original recovery image or an authorized same-unit recovery readback, together with verified GPT and eMMC geometry for the intended backup. When available, preserve the original bytes and hash, compare independent reads, and inspect a copy for the boot header, recovery ramdisk compression, DTBO, MediaTek trailers and AVB/signature evidence. Magisk v31.1 ARMv7 applicability to this exact firmware remains unverified. Separately establish an authorized unlock and recovery entry procedure before a later Android-with-Magisk and normal-return test. Then use the existing one-shot Cage/Qt bundle. Stock Fastboot-to-Android return was already verified. The touchscreen test remained skipped.

Private logs are under `~/.cache/m7-dev/recovery-discovery.781k7MCG/`. Existing reports, images and runtime artifacts were preserved.


## 30 November 2026 follow-up · Upstream stock recovery provenance

**BLOCKED.** No trusted untouched recovery image was obtained for the 1 GB Wi-Fi TB-7305F (`ZA550172IN`) running `TB-7305F_S100093_221227_ROW`. The exact-unit `recovery` mapping remains `/dev/block/mmcblk0p8` from the previous audit. Partition length and an authorized readback route remain unknown.

### Upstream public audit

- **VERIFIED.** Upstream exposed one branch, `main`, at `b785c577c35a80768d97ca2aaf7f333c49b82d19`. Its 18 reachable commits contained no recovery image or firmware archive. The largest historical tracked blob was 26,667 bytes. GitHub returned no tags, releases or release assets, issues or pull requests. Discussions were disabled in the repository metadata and the public Discussions URL returned HTTP 404. [Commit history](https://github.com/brtwrs/lenovo-m7-linux/commits/main/) · [Repository metadata](https://api.github.com/repos/brtwrs/lenovo-m7-linux) · [Releases](https://github.com/brtwrs/lenovo-m7-linux/releases)
- **VERIFIED.** The author's public repo list showed the M7 project and separate Tab M8 and M11 projects. Their default-branch trees yielded no M7 firmware or recovery artifact. The public gist list was empty. **UNKNOWN.** The maintainer may still have a private backup. [Public repositories](https://github.com/brtwrs?tab=repositories) · [Tab M8 TB300FU](https://github.com/brtwrs/lenovo-m8-linux) · [Tab M11 TB330FU](https://github.com/brtwrs/lenovo-m11-linux)
- **VERIFIED.** Upstream identifies the Wi-Fi TB-7305F and Android 9 Go build ID `PPR1.180610.011`. Its guide references the operator's own stock `recovery.bin` backup and reports a Magisk v31.1 `armeabi-v7a` recovery test. The full Lenovo build, exact recovery partition length and image SHA-256 are unpublished in the audited materials. The guide also reports that normal Android restores stock recovery on its reference setup. Behavior after Android-with-Magisk with `para` untouched remains unverified on our unit. [Upstream overview](https://github.com/brtwrs/lenovo-m7-linux/blob/b785c577c35a80768d97ca2aaf7f333c49b82d19/docs/01-overview.md) · [Upstream recovery boot notes](https://github.com/brtwrs/lenovo-m7-linux/blob/b785c577c35a80768d97ca2aaf7f333c49b82d19/docs/02-unlock-and-root.md)

### Exact-build listings

All third-party rows advertise `TB-7305F_S100093_221227_ROW`. Listed sizes are site metadata. No archive bytes, measured byte count, package manifest, verifiable SHA-256 or original-versus-patched recovery status was established for any listing. No listing qualified for offline Magisk inspection or established a restoration route.

| Source | Advertised hardware and size | Access and provenance |
| --- | --- | --- |
| [HalabTech file 752514](https://support.halabtech.com/index.php?a=downloads&b=file&id=752514) | TB-7305F, RAM and machine type unspecified. 878.00 MB. | Third-party listing. Prior public download returned HTTP 410 through the web fetch and 403 from Arch. |
| [HalabTech LST entry](https://support.halabtech.com/index.php?a=downloads&b=folder&id=69452) | TB-7305F, RAM and machine type unspecified. 878.80 MB. | Separate third-party entry labeled for LST flashing with server authentication. No evidence ties it to file 752514 or establishes an authorized power-off recovery path for this unit. |
| [ROM Developers file 154488](https://romdevelopers.com/index.php?a=downloads&b=file&id=154488) | TB-7305F, RAM and machine type unspecified on the [parent listing](https://romdevelopers.com/index.php?a=downloads&b=folder&id=25847). The site shows 878.00 GB. | Third-party listing. Download previously redirected to sign-in and the page advertises paid access. The exact entry did not appear in the inspected [1 GB subfolder](https://romdevelopers.com/index.php?a=downloads&b=folder&id=32039). |
| [MobiFirmware exact entry](https://mobifirmware.com/download/tb-7305f_s100093_221227_row-1g-ram-mobifirmware-com/) | TB-7305F, 1 GB claimed, machine type unspecified. Displayed 0.00 KB. | Third-party premium listing with login required. Actual size and package contents unknown. |

**UNKNOWN.** Exact-build searches and Lenovo's public Tab M7 download catalog yielded no verified OEM archive or standalone image. Public listings cannot establish the 1 GB hardware match or Lenovo origin. [Lenovo Tab M7 downloads](https://pcsupport.lenovo.com/us/en/products/tablets/m-series-tablets/tab-m7/downloads/driver-list)

### Next evidence needed

Review the unpublished maintainer draft in `~/.cache/m7-dev/upstream-recovery.3NVhWnmE/maintainer-issue-draft.md`. Request the full reference build and hardware variant, original recovery file and partition lengths, SHA-256 and acquisition provenance. A documented Lenovo-authorized recovery-only readback or a verified OEM package with reproducible extraction are alternatives if a matching backup is unavailable.

When a candidate arrives, retain and hash the original bytes. Distinguish a raw partition dump from a shorter packaged image. Inspect a copy for the Android boot image header, recovery ramdisk and compression, DTBO, MediaTek wrapper or trailer, and AVB or other signature coverage. Record how each provenance claim is supported before evaluating Magisk v31.1 ARMv7 recovery-mode applicability. Confirm the exact-unit boot-critical backup and authorized restoration and unlock routes separately. The stock Fastboot-to-Android return passed in the earlier audit. Android-with-Magisk entry and return with `para` untouched, physical Volume Up escape and the first Cage/Qt display remain unverified.


## 30 November 2026 follow-up · Root and first-display route

**GO for maintainer verification and offline checks. NO-GO for a device-side root or Linux boot today.** The target is the 1 GB Wi-Fi TB-7305F (`ZA550172IN`) on `TB-7305F_S100093_221227_ROW`. The last measured state was locked and AVB green. Normal Android returned after the read-only Fastboot session.

### Why this runtime needs privilege

The module runs in Android userspace. Magisk's `post-fs-data` hook selects a session and consumes the one-shot marker before starting Linux. The launcher controls Android init services, retains the HWC vendor stack in GPU mode, mounts and binds the chroot paths, runs a real chroot through Magisk's BusyBox, and controls display and networking. It also calls Magisk to update its boot-loop counter. The current launcher needs a privileged Android context with access to those operations. Another supported privileged entry point could replace Magisk if it also supplied those permissions and the required boot-time integration. [One-shot hook](../magisk-module/m7linux/post-fs-data.sh) · [Linux launcher](../magisk-module/m7linux/linux-boot.sh)

Upstream boots Android through Magisk-patched recovery on its legacy system-as-root reference unit. The target reports `ro.build.system_root_image=true`, has unsuffixed boot and recovery partitions, and has no active slot suffix. That supports the reference layout. Whether the exact target boot image supplies an effective ramdisk is unknown. Magisk requires an unlocked bootloader and directs devices without an effective boot ramdisk to its recovery path. The reference install guide still lacks the full Lenovo build identifier. [Upstream root guide](02-unlock-and-root.md) · [Magisk installation](https://topjohnwu.github.io/Magisk/install.html)

### Ranked routes

| Rank and route | Evidence and decision |
| --- | --- |
| **1. Standard LK/Fastboot unlock, then Magisk recovery** | **NO-GO for execution. Best-supported route to verify.** Our unit reported `mt8321_GO`, Android OEM-unlock allowance `1`, `unlocked: no`, `secure: yes` and Fastboot ability `16777216` (`0x01000000`). That word is consistent with the final FRP byte being `1` under the earlier little-endian analysis. Public MediaTek LK examples check nonzero. AOSP documents normalized `1`. The shipped Lenovo LK's actual unlock decision remains unknown. Upstream reports a different starting condition on an unspecified incremental build. Leave FRP untouched. Unlock acceptance is separate from root and a successful unlock can wipe userdata. [Earlier FRP assessment](#30-november-2026-follow-up--frp-flag-encoding) · [AOSP unlock guidance](https://source.android.com/docs/core/architecture/bootloader/locking_unlocking) |
| **2. Stock recovery acquisition without a firmware download** | **GO to request an authorized recovery-only export. NO-GO for device readback now.** Stock ADB exposed the recovery alias and the 5,710,646-byte `/system/recovery-from-boot.p` regular file in prior diagnostics. Raw block and geometry access were denied. No supported locked-device export was found. The patch is a conditional offline lead. AOSP Android 9 applies a delta to a matching source image and checks the resulting target digest. We still need the Lenovo patch recipe, exact source image, any auxiliary input and trusted output length/hash. A reconstructed image can qualify for offline inspection once verified. It would still lack the partition padding and provenance of a full same-unit dump unless independently established. [Stock evidence](recovery-gate.md#8-one-shot-option-a-compatibility) · [Android 9 applypatch](https://android.googlesource.com/platform/bootable/recovery/+/refs/tags/android-9.0.0_r47/applypatch/applypatch.cpp) |
| **3. Temporary Fastboot boot of a trusted compatible image** | **NO-GO.** The protocol defines a RAM boot action. The exact unit only demonstrated metadata queries and reboot. It did not establish boot-image acceptance, a locked authorized root payload, or recovery-mode support for a RAM-loaded image. A temporary boot could avoid a recovery partition write if the exact LK and image support it. It still needs a trusted compatible runnable image and its boot will not inherently prevent writes by the launched software. The AOSP Android 12 fastbootd vendor-boot fetch feature supplies no evidence of recovery export on this Android 9 LK. [Fastboot protocol](https://android.googlesource.com/platform/system/core/+/refs/heads/main/fastboot/README.md) · [AOSP fastbootd](https://source.android.com/docs/core/architecture/bootloader/fastbootd) |
| **4. Stock Android or recovery ADB root** | **NO-GO.** The observed fingerprint identifies a production `user/release-keys` build. Android 9 reference adbd rejects root on production builds. There is no documented Lenovo engineering shell or supported recovery export for this unit. Stock USB debugging has only demonstrated ordinary shell access. [Android 9 adbd source](https://android.googlesource.com/platform/system/core/+/refs/tags/android-9.0.0_r61/adb/services.cpp) |
| **5. Other community root recipes and app-sandbox Linux** | **NO-GO for the native Cage/Qt boot.** The 2020 Hovatek device thread names the 1 GB Android Go model, and the 2021 Magisk thread describes an already-unlocked TB-7305F and modified recovery. Neither supplies a verified match for `S100093_221227_ROW` or a locked, no-write route. The upstream history supplies no stronger firmware identity. An Android app sandbox can host separate Linux userspace, but cannot take over stock init services or give this chroot direct HWC access. [1 GB device report](https://www.hovatek.com/forum/thread-36178.html) · [Magisk report](https://www.hovatek.com/forum/thread-38240.html) · [Upstream history](https://github.com/brtwrs/lenovo-m7-linux/commits/main/) |

### Minimum route to the first display

1. Review and manually publish the revised maintainer draft at `~/.cache/m7-dev/upstream-recovery.3NVhWnmE/maintainer-issue-ready.md` if contact is still pending. Ask for the full reference build, standard unlock acceptance with FRP untouched, temporary boot evidence and an original or authorized recovery-only backup. Existing stock measurements already establish normal Fastboot-to-Android return.
2. Validate the first credible route that answers those questions. Check exact image provenance, length and hashes, then inspect the header, ramdisk, MediaTek layout and AVB coverage offline. Confirm a supported restore route and back up user data before considering any separately authorized unlock. Prefer a demonstrated RAM boot if it provides the required Android-with-root context and a clean return.
3. Keep persistent Linux markers unset and `para` untouched in the planned experiment. Under separate authorization, confirm root in Android userspace and a normal Android return before one-shot Linux mode. Keep the first-display fallback armed through the Qt trial as proposed earlier. Require an operator-visible Cage/Qt frame and the subsequent normal Android boot. SSH, a Qt process, and a first rendered frame are separate checks.

No live device commands were needed. This review used the saved exact-device results, pinned upstream files, and targeted root/boot evidence.


## 30 November 2026 follow-up · M10 offline stock recovery reconstruction

**GO for offline reconstruction once the exact inputs are verified. NO-GO with the files currently available.** A single authorized ADB device matched the TB-7305F fingerprint and incremental build `TB-7305F_S100093_221227_ROW`. It reported `ro.build.system_root_image=true`, locked boot and green Verified Boot. The session used ordinary ADB properties, file metadata, a file pull and a file checksum. It did not read a raw partition or write to the device.

| Requested path | Stock ADB result |
| --- | --- |
| `/system/bin/install-recovery.sh` | Permission denied for metadata, direct pull and ordinary shell read. No script bytes or hash acquired. |
| `/system/etc/install-recovery.sh` | No such file or directory. |
| `/system/recovery-from-boot.p` | Regular file, 5,710,646 bytes on tablet and host. SHA-256 matched on both sides: `2c6b99744bda4b94afa15c8bb0ed61ed9b95f8c93b9345e4643be1184d6ba581`. |
| `/system/etc/recovery-resource.dat` | No such file or directory. |

The additional checks for `/vendor/bin/install-recovery.sh`, `/vendor/etc/install-recovery.sh`, `/vendor/etc/recovery-resource.dat` and `/system/etc/recovery.img` also returned `No such file or directory`. Stock records map `boot` to `/dev/block/mmcblk0p7` and `recovery` to `/dev/block/mmcblk0p8`. These are observed aliases. The exact source and destination tokens in Lenovo's installer, its expected boot size and SHA-1, and its expected recovery size and SHA-1 were unavailable. The complete script could not be preserved. [Earlier geometry evidence](#30-november-2026-follow-up--original-recovery-discovery-and-geometry)

### Patch structure and source requirements

- **VERIFIED.** The first eight bytes are `BSDIFF40` (`42 53 44 49 46 46 34 30`). Its header declares **16,777,216 output bytes (16 MiB)**. The three bzip2 streams decoded cleanly. Their compressed lengths were 2,004 bytes for control, 5,493 for diff, and 5,703,117 for extra. The 395 control tuples consume 11,092,878 source-delta bytes and 5,684,338 literal bytes. Those totals account for the declared output. The patch contains no trusted expected SHA-1 for either image.
- **VERIFIED at format level.** Android 9 r8 releasetools selects BSDIFF for `system_root_image=true` and supplies no bonus resource in that branch. This matches the on-device system-as-root property, patch magic and absent resource. The pinned Android 9 `applypatch` dispatches `BSDIFF40` to its BSDIFF implementation and checks the output SHA-1. Its partition-writing entry point was inspected as source only. A host BSDIFF decoder can write the output to an ordinary file. [Pinned recovery patch generator](https://android.googlesource.com/platform/build/+/android-9.0.0_r8/tools/releasetools/common.py#1834) · [Pinned Android 9 applypatch](https://android.googlesource.com/platform/bootable/recovery/+/android-9.0.0_r8/applypatch/applypatch.cpp#596)
- **BLOCKED.** No verified exact boot image or install script was found in targeted filename checks of current project/cache and download locations, the saved inventory of 31,255 host filenames, or 39 readable indexes of existing archives. One archive labeled as a driver utility could not be indexed due to RAR encryption. Targeted searches for a standalone exact-build boot image produced no verifiable source. No firmware was downloaded and no patch was applied to candidate bytes.

### Next input needed

Obtain the untouched boot image used as the patch source for `TB-7305F_S100093_221227_ROW` and the complete same-build Lenovo install script or authenticated equivalent metadata for both source and target. Verify the input against the script's boot length and SHA-1. Apply the captured patch to a host file. Require the output length to match both the script and the 16,777,216-byte header declaration, and require its SHA-1 to match Lenovo's expected recovery digest. Then record the output SHA-256 and inspect its wrapper, ramdisk and any AVB or other signature coverage offline.

The 16 MiB figure describes the expected reconstructed image payload. Actual recovery partition capacity, any remaining padding, and signature compatibility are still unknown. No output image, output SHA-256 or full partition backup exists from this investigation.

The copied stock patch, ADB logs, archive index results and patch analysis are private under `~/.cache/m7-dev/m10-recovery.ePSH0wZt/`. The existing Linux runtime archive still matches its recorded SHA-256 `0696e7f5c3dc898c897488c70eded36df89e6e2f6de299c70c7028cc0cf689ef`.



## 30 November 2026 follow-up · M11 S100093 boot-image acquisition

**NO-GO for offline reconstruction.** No legitimate copy of HalabTech file `853918` or verified standalone stock boot image was obtained for the TB-7305F Wi-Fi, 1 GB, `ZA550172IN`, running `TB-7305F_S100093_221227_ROW`.

- **Verified listing.** On 4 May 2024 HalabTech listed `TB-7305F Dead Boot Repair [Scatter Firmware] [S100093] [Ram 1GB Only].zip` at 878.00 MB in folder `185378`. The filename claims the model, short build and RAM variant. The listing provides no full `221227_ROW` identity, machine type, Lenovo provenance or checksum. Its public Download action returned HTTP 410 through the web fetch. The Arch request to the listing returned HTTP 403. [File 853918](https://support.halabtech.com/index.php?a=downloads&b=file&id=853918) · [Folder 185378](https://support.halabtech.com/index.php?a=downloads&b=folder&id=185378)
- **Verified publisher announcement.** The public Martview post by `HALABTECH SUPPORT` repeats the filename and size. Inspection of the public HTML found a link to HalabTech's homepage and no public archive attachment or separate mirror for this item. Targeted searches using the filename, file ID, build string and public mirror hosts yielded no verified alternate copy. Targeted checks of the previous local inventory and existing downloads found no matching file. [Martview announcement](https://www.martview-forum.com/threads/latest-update-halabtech-support-3-5-2024-part-2.105366/)
- **Relationship unknown.** Earlier HalabTech file `752514` advertises the full `TB-7305F_S100093_221227_ROW` name and the same rounded size of 878.00 MB. The listings have separate IDs and dates. No archive hashes or manifests establish a relationship. Prior ROM Developers and MobiFirmware records supplied listing metadata only. [File 752514](https://support.halabtech.com/index.php?a=downloads&b=file&id=752514) · [Previous acquisition audit](recovery-gate.md#alternative-acquisition-audit)

### Archive contents and stock patch comparison

No package bytes were obtained. Presence of `boot.img`, `recovery.img`, a MediaTek scatter file, partition size metadata, and Lenovo's install script or checksum manifest all remain **UNKNOWN**. Archive length, image length, archive/image SHA-256, Lenovo boot and recovery SHA-1, and signed provenance remain unverified. No authenticated source supplied those values.

The captured stock `BSDIFF40` patch still hashes to `2c6b99744bda4b94afa15c8bb0ed61ed9b95f8c93b9345e4643be1184d6ba581`. Its declared output is 16,777,216 bytes. The patch hash identifies the delta and the length describes its output. Neither authenticates an input boot image or proves recovery partition capacity. No candidate was applied. If a package arrives, verify its provenance and manifest offline, then match the boot image's length and SHA-1 against the same-build Lenovo install script or authenticated equivalent. Apply the delta on the host and require the expected recovery length and SHA-1 before recording SHA-256. [M10 patch evidence](#30-november-2026-follow-up--m10-offline-stock-recovery-reconstruction)

The next step is to review the unsent HalabTech request at `~/.cache/m7-dev/m11-boot.BJ2NybRN/halabtech-request-draft.md`. It asks for a legitimate copy of file `853918` or the untouched boot image with exact build and verification metadata. This follow-up used host files and public web sources.
