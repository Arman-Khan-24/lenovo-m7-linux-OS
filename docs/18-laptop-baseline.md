# Laptop-only Debian and Wayland baseline

The build uses Arch user/mount/PID namespaces with subordinate UID/GID mappings, a private binfmt mount, QEMU user emulation with `cortex-a7`, and a digest-pinned Debian Bookworm slim ARMv7 image. APT uses dated, signed Bookworm, updates and security snapshots. The archive keeps Debian copyright notices and package metadata. The upstream rootfs script is the source of the baseline package list.

Prerequisites: Linux with namespaced binfmt support (tested with Arch kernel 6.18), Bash, util-linux including `unshare`, `newuidmap` and `newgidmap` with subordinate mappings, `crane` and `qemu-arm-static` on PATH, plus network access to Docker Hub and Debian Snapshot. The tested local tools were Google go-containerregistry's crane v0.22.1 and QEMU user-static 7.2.0. The scripts are run as the normal laptop user.

From the fork's repository root, using two fresh output directories outside Git:

```sh
./rootfs/build-local.sh baseline "$HOME/.cache/m7-dev/my-baseline"
./rootfs/build-local.sh desktop "$HOME/.cache/m7-dev/my-desktop"
./rootfs/smoke-local.sh baseline "$HOME/.cache/m7-dev/my-baseline/debian-armhf.tar"
./rootfs/smoke-local.sh desktop "$HOME/.cache/m7-dev/my-desktop/debian-armhf.tar"
```

The scripts generate an uncompressed archive, exact package manifest, pinned inputs and checksums. Package inputs are pinned. Archive hashes can vary with generated package state and timestamps, so verify integrity with each build's own checksum and compare manifests for package reproducibility. The baseline mirrors the upstream package selection. The desktop profile adds Qt Quick 5, Qt Wayland and Weston solely for local testing. These images are Linux userspaces for the laptop. No proprietary device blobs or credentials are included.

The desktop smoke uses an isolated network namespace and runs both Weston and Qt as ARMHF processes under QEMU. It checks xdg-shell toplevel creation, submission of a Wayland buffer and Qt's frame-swap signal. Weston uses a 1024×600 headless output with Pixman. Tablet EGL, HIDL, touchscreen, refresh timing and memory remain separate validation gates.

For the interactive x86-64 development preview on Arch with Qt 5 QML tooling:

```sh
QT_QUICK_BACKEND=software qmlscene-qt5 desktop-shell/Main.qml
```

Open Applications, type `set`, and press Enter to open Settings. Toggle Wi-Fi/Bluetooth, change volume and brightness, and switch theme. Hardware changes stay in the mock backend. Escape closes the open panel. The shell is a prototype with Settings as the available search result. Additional apps and window management are tracked under M4–M5.

Run the interaction regression with the installed Qt 5 development libraries:

```sh
g++ -std=c++17 -fPIC tests/shell-interaction.cpp -o /tmp/m7-shell-test \
  $(pkg-config --cflags --libs Qt5Quick Qt5Test)
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  /tmp/m7-shell-test desktop-shell/Main.qml
```

## Verified on the Arch laptop

| Profile | Debian | Package count | Uncompressed archive | Smoke |
| --- | --- | ---: | ---: | --- |
| Baseline | 12.15 armhf | 132 | 82,636,800 bytes | ARMHF core commands and OpenSSL ran |
| Desktop | 12.15 armhf | 294 | 263,106,560 bytes | ARMHF Weston and Qt Quick produced a Wayland frame |

Both final checksums verified, and each package manifest matched its first build. The offscreen Qt interaction test verified opening Settings through search, toggling mock Wi-Fi, changing brightness and volume, changing theme, and closing Settings. The original Qt launcher also built and stayed running on Arch with software rendering and no RTSP input.

The patch applicability check used libhybris `7079712a42ea2754adf747e70c6cc75764c8596e`, Droidian wlroots `599e4aa4febb1a9b1f2f8cd907f9117e5ad315e8`, and Cage `aa91af32a5a2bf0aaa83b1768e868808447c9936`. The next compatibility test is an isolated build of those pinned graphics components, followed by the first device-side hardware validation after the recovery gates.

## M5 shell and M6 minimal comparison

Build the Qt 5 launcher and open the desktop preview:

```sh
./desktop-shell/build-local.sh "$HOME/.cache/m7-dev/new-shell"
QT_QUICK_BACKEND=software "$HOME/.cache/m7-dev/new-shell/m7-shell" desktop-shell/Main.qml
```

The shell launches Files and Terminal as independent processes on demand. It uses Thunar and XFCE Terminal on Arch X11, and tries PCManFM-Qt and Foot first under Wayland. Install those apps separately in the environment where they are used. App startup failures are shown in the shell's notifications panel. Hardware stays mocked and the notifications panel currently covers internal launch failures. Standalone Wayland clients, a compositor-owned desktop surface, layer-shell panels, OSK and notification daemon integration are separate tests and integration work.

```sh
./rootfs/build-local.sh minimal "$HOME/.cache/m7-dev/new-minimal"
./rootfs/smoke-local.sh minimal "$HOME/.cache/m7-dev/new-minimal/debian-armhf.tar"
```

| Matched graphics workload | Debian desktop | Minimal Debian |
| --- | ---: | ---: |
| Packages installed | 294 | 277 |
| Uncompressed tar bytes | 263,106,560 | 254,003,200 |
| ARMHF desktop render, concurrent client, xdg-popup | Pass | Pass |

The reduction is 9,103,360 bytes, about 8.7 MiB on disk. Minimal retains glibc, Qt, Weston, Wi-Fi, DHCP and iproute2. It drops OpenSSH and its unique dependencies, procps, psmisc, nano and standalone less. BusyBox provides commands for on-demand diagnostics. Both images use the same renderer, client scripts and guest architecture test. This verifies package and client behavior. The tablet RAM delta is unmeasured. Tools that were never running affect storage more directly than idle RAM. Defer a Buildroot glibc port until an on-device budget points to a cost it can remove.

For M6 RAM comparison, use the same compositor, shell, screen state, refresh, Wi-Fi association and audio readiness on the tablet. Keep debug access and startup services equivalent, except for the single process/service selection under test. Repeat the full idle workload for three cold boots per profile, five samples per boot. Record startup time, physical usage, headroom, PSS coverage and storage. Change one feature at a time and rerun hardware parity.

A matched local PSS probe is available by passing `--measure` to each desktop smoke command. Five samples were taken with Weston and the Qt shell resident, before launching the popup client. Median PSS for the pair was 92.6 MiB on the desktop image and 93.7 MiB on minimal. The processes include QEMU user-emulation memory and differ in host page-cache and shared-page residency. These results show no measured idle RAM reduction at this scope. SSH was inactive in both profiles. The tablet still needs the standard three-boot comparison.

The revised shell passed synthetic touchscreen tap and portrait status-bar spacing tests in addition to landscape controls, application search and local notifications. External launch paths were exercised with test command stand-ins. Actual file-manager and terminal windows were represented by independent test clients in the Sway protocol smoke.
