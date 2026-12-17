# Pinned graphics and multi-window evaluation

The tablet reference stays Debian ARMHF, Halium 9 Bionic, libhybris, Droidian wlroots and Cage. This build works on Arch using a private ARMHF chroot with Cortex-A7 user emulation. It never opens tablet devices.

```sh
export PATH="$HOME/.cache/m7-dev/bin:$PATH"
./graphics/build-pinned.sh "$HOME/.cache/m7-dev/baseline-verified/debian-armhf.tar" \
    "$HOME/.cache/m7-dev/new-graphics-run"
./graphics/build-sway.sh "$HOME/.cache/m7-dev/baseline-verified/debian-armhf.tar" \
    "$HOME/.cache/m7-dev/new-graphics-run/graphics-armhf.tar" \
    "$HOME/.cache/m7-dev/new-sway-run"
```

Host dependencies are Git, curl, GNU tar, SHA-256 tools, the existing namespace prerequisites and QEMU. Guest dependencies include GCC 12, glibc 2.36, autotools, Meson, Ninja, EGL/GLES, Wayland, DRM/GBM development files, Pixman, libinput, libudev and libseat. DRM development files are compile dependencies. The target display path uses hwcomposer.

| Dependency | Pinned version |
| --- | --- |
| libhybris | `7079712a42ea2754adf747e70c6cc75764c8596e` |
| Halium Android 9 headers | `00543b4ff3f56a9f96be336df276365aef46f8a2` |
| Droidian wlroots | `599e4aa4febb1a9b1f2f8cd907f9117e5ad315e8` |
| Cage 0.1.3 | `aa91af32a5a2bf0aaa83b1768e868808447c9936` |
| Wayland source header | Debian Wayland 1.21.0 source archive, checked SHA-256 in the build script |

The upstream M7 patches apply cleanly. Two package-install attempts failed because the dated Snapshot redirect for the GCC 12 C++ package closed the connection. For that specific failure, download the exact ARMHF package `g++-12_12.2.0-14+deb12u1_armhf.deb` from [Debian's GCC 12 archive](https://deb.debian.org/debian/pool/main/g/gcc-12/), and pass its path as `M7_GCC_DEB`. The guest checks the package against its signed APT index before use.

The first compile reached libhybris's Wayland EGL module and failed on missing `wayland-egl-backend.h`. Bookworm's development package provides the public Wayland EGL headers. The build now supplies the expected private header from the matching Wayland source release, with the original notice, for that compile. This is a build dependency and does not modify stock Wayland or the upstream M7 patches.

The corrected libhybris build compiled its Wayland EGL module and installed successfully. Droidian wlroots linked as `libwlroots.so.7d`. The first Cage configuration missed `wlroots.pc` because Meson installed it under `/opt/wlr/lib/pkgconfig` in this environment. The local recipe now explicitly configures `--libdir=lib/arm-linux-gnueabihf` so installed metadata and libraries match the expected path. Reuse the pin and check the actual linker inputs rather than changing the wlroots version to make Meson pass.

A successful local build must produce ARM ELF32 EABI hard-float objects, resolve Debian-side linker dependencies, and retain the custom wlroots soname and libhybris EGL/GLES/HWC link dependencies. Runtime Android libraries, Binder services, Mali and HWC require the exact tablet environment. A laptop link test cannot establish that runtime ABI.

The three-component build completed in the private ARMHF guest. `cage -v` printed `Cage version 0.1.3`. Cage and libhybris EGL report ELF32 ARM EABI5 hard-float, with VFP register arguments. `ldd` resolved the custom wlroots soname and the libhybris EGL/GLES/HWC libraries under `/opt`. The archive is 12,861,440 bytes and includes third-party notices. It has no Android runtime blobs. The build leaves those dependencies to the approved tablet validation.

## Compositor choice

| Candidate | Evidence and disposition |
| --- | --- |
| Cage 0.1.3 | Retain as single-session hardware control. Existing M7 patch forwards `wl_touch.frame` and disables unsupported direct scan-out. |
| Sway 1.6.1, sibling compatibility port | Recommended exact-stack candidate. The [Lenovo M8 port](https://github.com/brtwrs/lenovo-m8-linux/blob/ef6f03069a8f043ea5b98543122282ef569f7034/docs/06-sway.md) uses the identical Droidian wlroots pin. Its patch and shim adapt the unstable API and add touch frames. The Sway source exposes layer-shell, virtual keyboard, text-input-v3 and input-method-v2. The patch applies and compiles against the M7 archive with pinned Sway `3b1effdfa5f4777799f4fc3da00554b5b8d035e0`. |
| Sway 1.5.1 | Declares wlroots `>=0.12,<0.13`, and exposes the right keyboard/IME protocol families. Its view code expects a different subsurface structure, and its touch code lacks `wlr_seat_touch_notify_frame`. The sibling port is a better starting point. |
| labwc | 0.1.0 accepts the wlroots version number and supports layer-shell, but has no matching input-method/virtual-keyboard implementation in the inspected tree. 0.2.1 requires wlroots 0.13. Current 0.20.x expects wlroots 0.20.x. |
| Weston | Laptop-only software reference. Useful for ARMHF client layout and xdg-shell tests. It has a different backend and shell protocol. |

Do not treat an API match as a deployment gate. Validate two independently mapped toplevels, focus and stacking, grabbed and non-grabbed popups, touch down/up/frame and landscape coordinates, a layer-shell bar and dock reserving space, and text input across clients through a separately launched OSK. Test virtual keyboard/input-method protocol events and app text delivery. Compare old compositor security and maintenance needs with a practical update path before shipping.

## Verified on the laptop

Both ARMHF Debian profiles passed two-client concurrency and non-grabbing xdg-popup under headless Weston. The final Sway 1.6.1 build also linked against the exact M7 `libwlroots.so.7d` and reported its version under Cortex-A7 emulation. It preserves the Sway and Lenovo M8 MIT notices.

| Sway smoke check | Result |
| --- | --- |
| Two independent Qt Wayland clients | Both mapped as distinct processes on one 1024×600 output |
| Window focus | Switched through IPC and matched the focused window in the compositor tree |
| Layer-shell | swaybar issued a layer-surface request |
| xdg-popup | Qt issued a non-grabbing popup request |
| Keyboard | `wtype` delivered a key to the focused Qt client and the other client did not receive it |
| Text input and input method | Both Wayland globals advertised |
| Physical touch and popup grabs | Pending actual tablet or suitable seat emulation |
| OSK UI and automatic activation | Pending integration and text-input activation tests |
| Mali 400 / Android HWC | Pending approved tablet test |

Run the laptop smoke with `graphics/test-sway-local.sh DESKTOP_ROOTFS GRAPHICS_TAR SWAY_TAR`. It runs Mesa software rendering in a private guest. The Sway compatibility recipe defaults the absent optional XWayland pkg-config field to false and adapts two Sway texture calls from DRM fourcc to the older wlroots `wl_shm_format` API. The test guest supplies private POSIX shared memory for the keymap and uses an IPC deadline suitable for QEMU. Earlier runs exposed each of those gaps before the final smoke passed.

Next, finish the recovery gate in [firmware compatibility](16-firmware-compatibility.md). After separate authorization, use a one-shot Option A boot with the reference Cage stack to validate HWC, gralloc, calibrated physical touch, Wi-Fi and audio. Capture the vendor-only and full-home memory stages before switching the compositor to Sway. On the laptop, the next desktop integration work is turning the Qt prototype's top bar and dock into layer-shell surfaces and adding a real OSK and app-notification API.
