# Standalone Debian for Lenovo Tab M7 TB-7305F

Fork of [brtwrs/lenovo-m7-linux](https://github.com/brtwrs/lenovo-m7-linux). The upstream hybrid implementation remains in the history and [historical README](docs/legacy-hybrid-readme.md).

## Project goal

Build a usable independent Debian ARMHF computer on the physical Lenovo Tab M7 TB-7305F, reusing the exact stock 4.9.117+ kernel, proven Linux PID 1 and Debian rootfs, and extracted vendor drivers, firmware and libraries.

Debian must boot with Linux PID 1 and provide direct display, input, Wi-Fi, Bluetooth keyboard/mouse, audio and a lightweight desktop without Android init, Android framework, AVNC or a VNC display server. Small vendor compatibility components are acceptable when their dependencies are explicit and they run under Linux supervision. An Android-hosted chroot is no longer the final architecture.

**Status, 17 December 2026: working temporary Debian desktop; permanent boot incomplete.** The physical tablet RAM-boots Debian 12 ARMHF with Linux PID 1, direct Xorg/Openbox display, an XFCE bottom panel, Wi-Fi, Bluetooth input, Firefox and compressed RAM swap. Normal reboot still returns to preserved Android. This is not a finished installation image.

The tablet now includes lightweight Settings with brightness and storage controls, app-grouped Task Manager RAM totals, and a Stream Deck-style PC controller with icons, live gauges and half-second telemetry. Linux external-display mode was physically confirmed; a floating Exit Display button returns to the tablet desktop. Its current stream transport uses Wi-Fi and an encrypted tunnel, with USB device presence/charging. Cable-only operation remains unfinished.

See [PC controls, tools and verified limitations](docs/25-pc-control-and-tools.md), [browser repair](docs/23-browser-repair.md) and [desktop controls](docs/24-desktop-controls.md). Earlier hardware claims in historical documents are dated evidence, not guarantees of this standalone setup.

See [the standalone implementation and acceptance record](docs/22-standalone-debian.md) for evidence, component gates and current work.

## Architecture

Stock bootloader -> unchanged stock kernel -> Linux early userspace -> Debian rootfs / Linux PID 1 -> Linux hardware services -> direct Xorg/Openbox desktop and Debian applications.

The desktop uses the existing framebuffer and evdev interfaces, Openbox, an XFCE panel, PCManFM-Qt desktop icons and native GTK utilities. GPU acceleration remains a later improvement. A VNC client is used only for the optional external-PC-display role; the tablet's own desktop runs directly on Xorg.

## Recovery and data preservation

Preserve the working stock boot/recovery route and same-device calibration. No LK/preloader patches, partition-table edits, relocking, FormatAll, FRP/seccfg changes or generic loader bypasses. Boot and storage experiments require an identified rollback path and checksummed originals. Test temporary boots before changing the default boot path. Do not reuse hard-coded partition indices without checking live aliases and geometry.

## Existing material

The [historical hybrid README](docs/legacy-hybrid-readme.md), Magisk scripts and Android-side helpers remain as reference and sources of reusable hardware knowledge. They are not the supported standalone installation procedure. Their hardware success claims do not establish standalone functionality.

The checkout contains extensive existing experimental work. Preserve it; reuse the documented artifacts rather than rebuilding prior milestones or deleting failed-attempt evidence.

## License

Project scripts and documentation are MIT licensed; third-party components retain their respective licenses. Extracted proprietary firmware and libraries are not included in Git.
